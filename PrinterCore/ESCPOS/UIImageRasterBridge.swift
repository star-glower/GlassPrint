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

    /// Composites 1-4 images vertically into a thermal photobooth film strip and dithers to a bitmap.
    public static func renderPhotoboothStrip(
        images: [UIImage],
        title: String,
        dateText: String,
        showSprockets: Bool,
        paperWidth: PaperWidth,
        algorithm: DitheringAlgorithm,
        options: ImageAdjustmentOptions = .init()
    ) -> MonochromeBitmap? {
        let activeImages = Array(images.filter { $0.size.width > 0 && $0.size.height > 0 }.prefix(4))
        guard !activeImages.isEmpty else {
            return nil
        }

        let stripWidth = paperWidth.dotWidth
        let unit = CGFloat(stripWidth) / 576.0
        let sideBandWidth = showSprockets ? (54.0 * unit).rounded() : (20.0 * unit).rounded()
        let frameInnerWidth = max(64.0, CGFloat(stripWidth) - sideBandWidth * 2.0)
        let frameHeight = (frameInnerWidth * 0.72).rounded()
        let frameGap = (18.0 * unit).rounded()
        let topMargin = (24.0 * unit).rounded()
        let bottomMargin = (24.0 * unit).rounded()

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDate = dateText.trimmingCharacters(in: .whitespacesAndNewlines)
        let headerHeight: CGFloat = trimmedTitle.isEmpty ? 0.0 : (54.0 * unit).rounded()
        let footerHeight: CGFloat = trimmedDate.isEmpty ? 0.0 : (48.0 * unit).rounded()

        let framesTotalHeight =
            CGFloat(activeImages.count) * frameHeight
            + CGFloat(max(0, activeImages.count - 1)) * frameGap
        let stripHeight = max(
            1,
            Int((topMargin + headerHeight + framesTotalHeight + footerHeight + bottomMargin).rounded())
        )
        let bytesPerRow = stripWidth * 4
        var rgba = [UInt8](repeating: 255, count: bytesPerRow * stripHeight)

        let rendered: Bool = rgba.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: baseAddress,
                      width: stripWidth,
                      height: stripHeight,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else {
                return false
            }

            context.interpolationQuality = .high
            context.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
            context.fill(CGRect(x: 0, y: 0, width: stripWidth, height: stripHeight))

            // Flip into UIKit's top-left coordinate system for upright text and UIImage orientation handling.
            context.translateBy(x: 0, y: CGFloat(stripHeight))
            context.scaleBy(x: 1.0, y: -1.0)

            UIGraphicsPushContext(context)
            defer { UIGraphicsPopContext() }

            if showSprockets {
                let leftRail = CGRect(x: 0, y: 0, width: sideBandWidth, height: CGFloat(stripHeight))
                let rightRail = CGRect(
                    x: CGFloat(stripWidth) - sideBandWidth,
                    y: 0,
                    width: sideBandWidth,
                    height: CGFloat(stripHeight)
                )
                context.setFillColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
                context.fill(leftRail)
                context.fill(rightRail)

                let holeWidth = max(8.0, (22.0 * unit).rounded())
                let holeHeight = max(12.0, (30.0 * unit).rounded())
                let holePitch = max(holeHeight + 10.0, (48.0 * unit).rounded())
                let holeRadius = max(2.0, (4.0 * unit).rounded())
                let leftHoleX = ((sideBandWidth - holeWidth) / 2.0).rounded()
                let rightHoleX = (CGFloat(stripWidth) - sideBandWidth + (sideBandWidth - holeWidth) / 2.0).rounded()

                context.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
                var holeY = (14.0 * unit).rounded()
                while holeY + holeHeight <= CGFloat(stripHeight) - (8.0 * unit) {
                    let leftPath = UIBezierPath(
                        roundedRect: CGRect(x: leftHoleX, y: holeY, width: holeWidth, height: holeHeight),
                        cornerRadius: holeRadius
                    )
                    let rightPath = UIBezierPath(
                        roundedRect: CGRect(x: rightHoleX, y: holeY, width: holeWidth, height: holeHeight),
                        cornerRadius: holeRadius
                    )
                    leftPath.fill()
                    rightPath.fill()
                    holeY += holePitch
                }
            } else {
                let inset = (8.0 * unit).rounded()
                let borderRect = CGRect(
                    x: inset,
                    y: inset,
                    width: CGFloat(stripWidth) - inset * 2.0,
                    height: CGFloat(stripHeight) - inset * 2.0
                )
                context.setStrokeColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
                context.setLineWidth(max(2.0, (3.0 * unit).rounded()))
                context.stroke(borderRect)
            }

            let centerStyle = NSMutableParagraphStyle()
            centerStyle.alignment = .center
            centerStyle.lineBreakMode = .byTruncatingTail

            var cursorY = topMargin
            if !trimmedTitle.isEmpty {
                let titleFont = UIFont.systemFont(ofSize: max(18.0, (30.0 * unit).rounded()), weight: .heavy)
                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: titleFont,
                    .foregroundColor: UIColor.black,
                    .kern: 2.0 * unit,
                    .paragraphStyle: centerStyle
                ]
                let titleRect = CGRect(
                    x: sideBandWidth + (6.0 * unit),
                    y: cursorY + (4.0 * unit),
                    width: max(1.0, frameInnerWidth - (12.0 * unit)),
                    height: headerHeight - (8.0 * unit)
                )
                (trimmedTitle as NSString).draw(in: titleRect, withAttributes: titleAttrs)
                cursorY += headerHeight
            }

            let innerPadding = showSprockets ? (10.0 * unit).rounded() : 0.0
            let photoWidth = max(32.0, frameInnerWidth - innerPadding * 2.0)
            let photoX = sideBandWidth + innerPadding

            for (idx, image) in activeImages.enumerated() {
                let frameRect = CGRect(x: photoX, y: cursorY, width: photoWidth, height: frameHeight)

                // Aspect-fill crop so every shot fills its booth frame cleanly.
                let widthScale = frameRect.width / image.size.width
                let heightScale = frameRect.height / image.size.height
                let fillScale = max(widthScale, heightScale)
                let drawnWidth = image.size.width * fillScale
                let drawnHeight = image.size.height * fillScale
                let drawRect = CGRect(
                    x: frameRect.midX - drawnWidth / 2.0,
                    y: frameRect.midY - drawnHeight / 2.0,
                    width: drawnWidth,
                    height: drawnHeight
                )

                context.saveGState()
                context.clip(to: frameRect)
                image.draw(in: drawRect)
                context.restoreGState()

                context.setStrokeColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
                context.setLineWidth(max(1.5, (2.0 * unit).rounded()))
                context.stroke(frameRect)

                cursorY += frameHeight
                if idx < activeImages.count - 1 {
                    cursorY += frameGap
                }
            }

            if !trimmedDate.isEmpty {
                let dateFont = UIFont.monospacedSystemFont(ofSize: max(14.0, (20.0 * unit).rounded()), weight: .semibold)
                let dateAttrs: [NSAttributedString.Key: Any] = [
                    .font: dateFont,
                    .foregroundColor: UIColor.black,
                    .kern: 1.5 * unit,
                    .paragraphStyle: centerStyle
                ]
                let dateRect = CGRect(
                    x: sideBandWidth + (6.0 * unit),
                    y: cursorY + (14.0 * unit),
                    width: max(1.0, frameInnerWidth - (12.0 * unit)),
                    height: footerHeight - (10.0 * unit)
                )
                (trimmedDate as NSString).draw(in: dateRect, withAttributes: dateAttrs)
            }

            return true
        }

        guard rendered else {
            return nil
        }

        let grayscale = DitheringEngine.fromRGBA(width: stripWidth, height: stripHeight, rgba: rgba)
        return DitheringEngine.dither(grayscale, algorithm: algorithm, options: options)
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
