#if canImport(UIKit)
import UIKit
import SwiftUI
import PDFKit

/// Bridges UIKit images, PDF documents, and SwiftUI views into thermal-ready grayscale/bitmap data.
public enum UIImageRasterBridge {
    /// Renders `image` upright onto a white background at `targetWidth` and converts to grayscale.
    public static func makeGrayscaleImage(from image: UIImage, targetWidth: Int) -> GrayscaleImage? {
        guard targetWidth > 0, image.size.width > 0, image.size.height > 0 else {
            return nil
        }

        let width = targetWidth
        let aspectRatio = image.size.height / image.size.width
        let height = max(1, Int((CGFloat(width) * aspectRatio).rounded()))
        let bytesPerRow = width * 4
        var rgba = [UInt8](repeating: 255, count: bytesPerRow * height)

        let rendered: Bool = rgba.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else {
                return false
            }

            context.interpolationQuality = .high
            context.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))

            // Flip into UIKit's top-left coordinate system so UIImage.draw respects imageOrientation.
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1.0, y: -1.0)

            UIGraphicsPushContext(context)
            defer { UIGraphicsPopContext() }
            image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        guard rendered else {
            return nil
        }
        return DitheringEngine.fromRGBA(width: width, height: height, rgba: rgba)
    }

    /// Resizes, adjusts, and dithers a `UIImage` for the specified thermal paper width.
    public static func makeDitheredBitmap(
        from image: UIImage,
        paperWidth: PaperWidth,
        algorithm: DitheringAlgorithm,
        options: ImageAdjustmentOptions = .init()
    ) -> MonochromeBitmap? {
        guard let grayscale = makeGrayscaleImage(from: image, targetWidth: paperWidth.dotWidth) else {
            return nil
        }
        return DitheringEngine.dither(grayscale, algorithm: algorithm, options: options)
    }

    /// Builds an 8-bit grayscale `UIImage` preview from a packed `MonochromeBitmap`.
    public static func makePreviewImage(from bitmap: MonochromeBitmap) -> UIImage? {
        guard bitmap.width > 0, bitmap.height > 0, bitmap.bytesPerRow > 0 else {
            return nil
        }

        let width = bitmap.width
        let height = bitmap.height
        var pixels = [UInt8](repeating: 255, count: width * height)

        for y in 0..<height {
            let rowOffset = y * width
            for x in 0..<width {
                if bitmap.isDotBlack(x: x, y: y) {
                    pixels[rowOffset + x] = 0
                }
            }
        }

        let cgImage: CGImage? = pixels.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width,
                      space: CGColorSpaceCreateDeviceGray(),
                      bitmapInfo: CGImageAlphaInfo.none.rawValue
                  ) else {
                return nil
            }
            return context.makeImage()
        }

        guard let cgImage else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }

    /// Renders up to `maxPages` pages of a PDF document into grayscale images sized to `paperWidth`.
    public static func renderPDFPages(
        from pdfData: Data,
        paperWidth: PaperWidth,
        maxPages: Int = 10
    ) -> [GrayscaleImage] {
        guard !pdfData.isEmpty, maxPages > 0, let document = PDFDocument(data: pdfData) else {
            return []
        }

        let targetWidth = paperWidth.dotWidth
        let pageCount = min(document.pageCount, maxPages)
        var pages: [GrayscaleImage] = []
        pages.reserveCapacity(pageCount)

        for index in 0..<pageCount {
            guard let page = document.page(at: index) else {
                continue
            }
            let boxBounds = page.bounds(for: .mediaBox)
            guard boxBounds.width > 0, boxBounds.height > 0 else {
                continue
            }

            let rotation = ((page.rotation % 360) + 360) % 360
            let effectiveSize: CGSize
            if rotation == 90 || rotation == 270 {
                effectiveSize = CGSize(width: boxBounds.height, height: boxBounds.width)
            } else {
                effectiveSize = boxBounds.size
            }

            let scale = CGFloat(targetWidth) / effectiveSize.width
            let targetHeight = max(1, Int((effectiveSize.height * scale).rounded()))
            let bytesPerRow = targetWidth * 4
            var rgba = [UInt8](repeating: 255, count: bytesPerRow * targetHeight)

            let rendered: Bool = rgba.withUnsafeMutableBytes { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress,
                      let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                      let context = CGContext(
                          data: baseAddress,
                          width: targetWidth,
                          height: targetHeight,
                          bitsPerComponent: 8,
                          bytesPerRow: bytesPerRow,
                          space: colorSpace,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                      ) else {
                    return false
                }

                context.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
                context.fill(CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))

                context.saveGState()
                context.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: context)
                context.restoreGState()
                return true
            }

            if rendered {
                pages.append(DitheringEngine.fromRGBA(width: targetWidth, height: targetHeight, rgba: rgba))
            }
        }

        return pages
    }

    /// Renders a SwiftUI view at exact thermal dot width (`1:1` scale) in light mode on white.
    @MainActor
    public static func renderSwiftUIView<V: View>(_ view: V, paperWidth: PaperWidth) -> UIImage? {
        let targetWidth = CGFloat(paperWidth.dotWidth)
        let sizedView = view
            .frame(width: targetWidth)
            .background(Color.white)
            .environment(\.colorScheme, .light)

        let renderer = ImageRenderer(content: sizedView)
        renderer.scale = 1.0
        renderer.proposedSize = ProposedViewSize(width: targetWidth, height: nil)
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
#endif
