import Foundation

/// A single-channel 8-bit grayscale image where `0` is black and `255` is white.
public struct GrayscaleImage: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.pixels = pixels
    }
}

/// Image tone adjustments applied prior to dithering for thermal output.
public struct ImageAdjustmentOptions: Sendable, Equatable, Codable {
    /// Brightness offset in `-1.0...1.0`, scaled to `-255...255`.
    public var brightness: Double
    /// Contrast multiplier pivoted around mid-gray (`128`).
    public var contrast: Double
    /// Cutoff threshold where values strictly below become black dots.
    public var threshold: UInt8
    /// When `true`, inverts grayscale intensities before dithering.
    public var invert: Bool
    /// Gamma exponent applied to normalized intensity (`> 1.0` darkens midtones, `< 1.0` lightens).
    public var gamma: Double

    private enum CodingKeys: String, CodingKey {
        case brightness
        case contrast
        case threshold
        case invert
        case gamma
    }

    public init(
        brightness: Double = 0.0,
        contrast: Double = 1.0,
        threshold: UInt8 = 128,
        invert: Bool = false,
        gamma: Double = 1.0
    ) {
        self.brightness = brightness
        self.contrast = contrast
        self.threshold = threshold
        self.invert = invert
        self.gamma = gamma
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.brightness = try container.decode(Double.self, forKey: .brightness)
        self.contrast = try container.decode(Double.self, forKey: .contrast)
        self.threshold = try container.decode(UInt8.self, forKey: .threshold)
        self.invert = try container.decode(Bool.self, forKey: .invert)
        self.gamma = try container.decodeIfPresent(Double.self, forKey: .gamma) ?? 1.0
    }
}

/// Packed 1-bit MSB-first monochrome bitmap ready for ESC/POS raster encoding.
/// Bit value `1` represents a printed (black) dot; bit value `0` represents white.
public struct MonochromeBitmap: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public let bytesPerRow: Int
    public let packedData: Data

    public init(width: Int, height: Int, bytesPerRow: Int, packedData: Data) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.bytesPerRow = max(0, bytesPerRow)
        self.packedData = packedData
    }

    /// Returns `true` when the dot at `(x, y)` is set to black in MSB-first layout.
    public func isDotBlack(x: Int, y: Int) -> Bool {
        guard x >= 0, x < width, y >= 0, y < height, bytesPerRow > 0 else {
            return false
        }
        let byteOffset = y * bytesPerRow + (x >> 3)
        guard byteOffset >= 0, byteOffset < packedData.count else {
            return false
        }
        let byte = packedData[packedData.index(packedData.startIndex, offsetBy: byteOffset)]
        let mask: UInt8 = 0x80 >> (x & 7)
        return (byte & mask) != 0
    }
}

/// Pure-Foundation grayscale conversion, resampling, adjustment, and dithering engine.
public enum DitheringEngine {
    /// Converts RGBA8888 bytes into grayscale using Rec.601 luminance.
    /// Transparent pixels are composited over white so thermal backgrounds stay unprinted.
    public static func fromRGBA(width: Int, height: Int, rgba: [UInt8]) -> GrayscaleImage {
        guard width > 0, height > 0 else {
            return GrayscaleImage(width: 0, height: 0, pixels: [])
        }
        let pixelCount = width * height
        var pixels = [UInt8](repeating: 255, count: pixelCount)

        for i in 0..<pixelCount {
            let base = i * 4
            guard base + 3 < rgba.count else {
                break
            }
            let alpha = Double(rgba[base + 3]) / 255.0
            let invAlpha = 1.0 - alpha
            let r = Double(rgba[base]) * alpha + 255.0 * invAlpha
            let g = Double(rgba[base + 1]) * alpha + 255.0 * invAlpha
            let b = Double(rgba[base + 2]) * alpha + 255.0 * invAlpha
            let luminance = 0.299 * r + 0.587 * g + 0.114 * b
            pixels[i] = clampToByte(luminance)
        }

        return GrayscaleImage(width: width, height: height, pixels: pixels)
    }

    /// Resizes a grayscale image to `targetWidth` while preserving aspect ratio.
    /// Uses area averaging when downscaling and bilinear interpolation when upscaling.
    public static func resize(_ image: GrayscaleImage, targetWidth: Int) -> GrayscaleImage {
        guard image.width > 0, image.height > 0, !image.pixels.isEmpty else {
            return GrayscaleImage(width: 0, height: 0, pixels: [])
        }
        let dstWidth = max(1, targetWidth)
        if dstWidth == image.width && image.pixels.count >= image.width * image.height {
            return image
        }

        let srcWidth = image.width
        let srcHeight = image.height
        let dstHeight = max(1, Int((Double(srcHeight) * (Double(dstWidth) / Double(srcWidth))).rounded()))
        var output = [UInt8](repeating: 255, count: dstWidth * dstHeight)

        if dstWidth < srcWidth {
            // Area averaging prevents aliasing on fine text and halftone patterns when downscaling.
            let xScale = Double(srcWidth) / Double(dstWidth)
            let yScale = Double(srcHeight) / Double(dstHeight)

            for dy in 0..<dstHeight {
                let sy0 = Double(dy) * yScale
                let sy1 = Double(dy + 1) * yScale
                let yStart = max(0, Int(sy0.rounded(.down)))
                let yEnd = min(srcHeight - 1, Int(sy1.rounded(.up)) - 1)

                for dx in 0..<dstWidth {
                    let sx0 = Double(dx) * xScale
                    let sx1 = Double(dx + 1) * xScale
                    let xStart = max(0, Int(sx0.rounded(.down)))
                    let xEnd = min(srcWidth - 1, Int(sx1.rounded(.up)) - 1)

                    var sum = 0.0
                    var weightSum = 0.0

                    if yStart <= yEnd && xStart <= xEnd {
                        for sy in yStart...yEnd {
                            let wy = min(sy1, Double(sy + 1)) - max(sy0, Double(sy))
                            for sx in xStart...xEnd {
                                let wx = min(sx1, Double(sx + 1)) - max(sx0, Double(sx))
                                let weight = wx * wy
                                sum += Double(pixel(in: image, x: sx, y: sy)) * weight
                                weightSum += weight
                            }
                        }
                    }

                    let sampled = weightSum > 0.0 ? (sum / weightSum) : 255.0
                    output[dy * dstWidth + dx] = clampToByte(sampled)
                }
            }
        } else {
            // Bilinear interpolation keeps upscaled gradients smooth.
            for dy in 0..<dstHeight {
                let srcY = min(
                    Double(srcHeight - 1),
                    max(0.0, (Double(dy) + 0.5) * Double(srcHeight) / Double(dstHeight) - 0.5)
                )
                let y0 = Int(srcY.rounded(.down))
                let y1 = min(srcHeight - 1, y0 + 1)
                let fy = srcY - Double(y0)

                for dx in 0..<dstWidth {
                    let srcX = min(
                        Double(srcWidth - 1),
                        max(0.0, (Double(dx) + 0.5) * Double(srcWidth) / Double(dstWidth) - 0.5)
                    )
                    let x0 = Int(srcX.rounded(.down))
                    let x1 = min(srcWidth - 1, x0 + 1)
                    let fx = srcX - Double(x0)

                    let p00 = Double(pixel(in: image, x: x0, y: y0))
                    let p10 = Double(pixel(in: image, x: x1, y: y0))
                    let p01 = Double(pixel(in: image, x: x0, y: y1))
                    let p11 = Double(pixel(in: image, x: x1, y: y1))

                    let top = p00 + (p10 - p00) * fx
                    let bottom = p01 + (p11 - p01) * fx
                    output[dy * dstWidth + dx] = clampToByte(top + (bottom - top) * fy)
                }
            }
        }

        return GrayscaleImage(width: dstWidth, height: dstHeight, pixels: output)
    }

    /// Applies contrast (around 128), brightness (`-1...1` scaled to `-255...255`), gamma, and optional inversion.
    public static func adjust(_ image: GrayscaleImage, options: ImageAdjustmentOptions) -> GrayscaleImage {
        guard image.width > 0, image.height > 0 else {
            return GrayscaleImage(width: 0, height: 0, pixels: [])
        }
        if options.brightness == 0.0 && options.contrast == 1.0 && options.gamma == 1.0 && !options.invert {
            return image
        }

        let clampedBrightness = options.brightness.isFinite ? min(1.0, max(-1.0, options.brightness)) : 0.0
        let brightnessOffset = clampedBrightness * 255.0
        let contrastFactor = options.contrast.isFinite ? max(0.0, options.contrast) : 1.0
        let clampedGamma = (options.gamma.isFinite && options.gamma > 0.0)
            ? min(5.0, max(0.1, options.gamma))
            : 1.0

        let pixelCount = image.width * image.height
        var output = [UInt8](repeating: 255, count: pixelCount)

        for i in 0..<pixelCount {
            let sourceValue = i < image.pixels.count ? image.pixels[i] : 255
            var value = (Double(sourceValue) - 128.0) * contrastFactor + 128.0 + brightnessOffset
            value = min(255.0, max(0.0, value.isNaN ? 128.0 : value))
            if clampedGamma != 1.0 {
                value = pow(value / 255.0, clampedGamma) * 255.0
            }
            if options.invert {
                value = 255.0 - value
            }
            output[i] = UInt8(min(255.0, max(0.0, value.rounded())))
        }

        return GrayscaleImage(width: image.width, height: image.height, pixels: output)
    }

    /// Rotates a grayscale image 90 degrees clockwise, mapping `(x, y)` in `W×H` to `(H - 1 - y, x)` in `H×W`.
    public static func rotate90Clockwise(_ image: GrayscaleImage) -> GrayscaleImage {
        guard image.width > 0, image.height > 0 else {
            return GrayscaleImage(width: 0, height: 0, pixels: [])
        }
        let srcWidth = image.width
        let srcHeight = image.height
        let dstWidth = srcHeight
        let dstHeight = srcWidth
        var output = [UInt8](repeating: 255, count: dstWidth * dstHeight)

        for y in 0..<srcHeight {
            let dstX = srcHeight - 1 - y
            for x in 0..<srcWidth {
                let dstY = x
                output[dstY * dstWidth + dstX] = pixel(in: image, x: x, y: y)
            }
        }

        return GrayscaleImage(width: dstWidth, height: dstHeight, pixels: output)
    }

    /// Standard 4×4 Bayer ordered dithering matrix with values `0...15`.
    private static let bayer4x4Matrix: [Double] = [
         0.0,  8.0,  2.0, 10.0,
        12.0,  4.0, 14.0,  6.0,
         3.0, 11.0,  1.0,  9.0,
        15.0,  7.0, 13.0,  5.0
    ]

    /// Converts a grayscale image into a 1-bit MSB-first monochrome bitmap using the selected algorithm.
    public static func dither(
        _ image: GrayscaleImage,
        algorithm: DitheringAlgorithm,
        options: ImageAdjustmentOptions = .init()
    ) -> MonochromeBitmap {
        guard image.width > 0, image.height > 0 else {
            return MonochromeBitmap(width: 0, height: 0, bytesPerRow: 0, packedData: Data())
        }

        let adjusted = adjust(image, options: options)
        let width = adjusted.width
        let height = adjusted.height
        let bytesPerRow = (width + 7) / 8
        let thresholdValue = Double(options.threshold)
        var packed = [UInt8](repeating: 0, count: bytesPerRow * height)

        switch algorithm {
        case .threshold:
            for y in 0..<height {
                let rowOffset = y * width
                let packedRowOffset = y * bytesPerRow
                for x in 0..<width {
                    let index = rowOffset + x
                    let value = index < adjusted.pixels.count ? adjusted.pixels[index] : 255
                    if value < options.threshold {
                        packed[packedRowOffset + (x >> 3)] |= (0x80 >> (x & 7))
                    }
                }
            }

        case .floydSteinberg:
            var work = makeWorkBuffer(from: adjusted)
            for y in 0..<height {
                let rowOffset = y * width
                let packedRowOffset = y * bytesPerRow
                for x in 0..<width {
                    let idx = rowOffset + x
                    let oldValue = work[idx]
                    let isBlack = oldValue < thresholdValue
                    let newValue = isBlack ? 0.0 : 255.0
                    if isBlack {
                        packed[packedRowOffset + (x >> 3)] |= (0x80 >> (x & 7))
                    }
                    let error = oldValue - newValue
                    addError(&work, width: width, height: height, x: x + 1, y: y, delta: error * (7.0 / 16.0))
                    addError(&work, width: width, height: height, x: x - 1, y: y + 1, delta: error * (3.0 / 16.0))
                    addError(&work, width: width, height: height, x: x, y: y + 1, delta: error * (5.0 / 16.0))
                    addError(&work, width: width, height: height, x: x + 1, y: y + 1, delta: error * (1.0 / 16.0))
                }
            }

        case .atkinson:
            var work = makeWorkBuffer(from: adjusted)
            for y in 0..<height {
                let rowOffset = y * width
                let packedRowOffset = y * bytesPerRow
                for x in 0..<width {
                    let idx = rowOffset + x
                    let oldValue = work[idx]
                    let isBlack = oldValue < thresholdValue
                    let newValue = isBlack ? 0.0 : 255.0
                    if isBlack {
                        packed[packedRowOffset + (x >> 3)] |= (0x80 >> (x & 7))
                    }
                    // Classic Atkinson diffuses 1/8 of the quantization error to 6 neighbors (6/8 total).
                    let diffused = (oldValue - newValue) / 8.0
                    addError(&work, width: width, height: height, x: x + 1, y: y, delta: diffused)
                    addError(&work, width: width, height: height, x: x + 2, y: y, delta: diffused)
                    addError(&work, width: width, height: height, x: x - 1, y: y + 1, delta: diffused)
                    addError(&work, width: width, height: height, x: x, y: y + 1, delta: diffused)
                    addError(&work, width: width, height: height, x: x + 1, y: y + 1, delta: diffused)
                    addError(&work, width: width, height: height, x: x, y: y + 2, delta: diffused)
                }
            }

        case .bayer4x4:
            let thresholdShift = thresholdValue - 128.0
            for y in 0..<height {
                let rowOffset = y * width
                let packedRowOffset = y * bytesPerRow
                let matrixRowOffset = (y & 3) * 4
                for x in 0..<width {
                    let index = rowOffset + x
                    let value = Double(index < adjusted.pixels.count ? adjusted.pixels[index] : 255)
                    let matrixThreshold = ((bayer4x4Matrix[matrixRowOffset + (x & 3)] + 0.5) / 16.0) * 255.0
                    if (value - thresholdShift) < matrixThreshold {
                        packed[packedRowOffset + (x >> 3)] |= (0x80 >> (x & 7))
                    }
                }
            }

        case .sierraLite:
            var work = makeWorkBuffer(from: adjusted)
            for y in 0..<height {
                let rowOffset = y * width
                let packedRowOffset = y * bytesPerRow
                for x in 0..<width {
                    let idx = rowOffset + x
                    let oldValue = work[idx]
                    let isBlack = oldValue < thresholdValue
                    let newValue = isBlack ? 0.0 : 255.0
                    if isBlack {
                        packed[packedRowOffset + (x >> 3)] |= (0x80 >> (x & 7))
                    }
                    // Sierra Lite (2-4A) distributes 2/4 right, 1/4 down-left, and 1/4 down.
                    let error = oldValue - newValue
                    addError(&work, width: width, height: height, x: x + 1, y: y, delta: error * 0.5)
                    addError(&work, width: width, height: height, x: x - 1, y: y + 1, delta: error * 0.25)
                    addError(&work, width: width, height: height, x: x, y: y + 1, delta: error * 0.25)
                }
            }
        }

        return MonochromeBitmap(
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            packedData: Data(packed)
        )
    }

    private static func pixel(in image: GrayscaleImage, x: Int, y: Int) -> UInt8 {
        let index = y * image.width + x
        guard index >= 0, index < image.pixels.count else {
            return 255
        }
        return image.pixels[index]
    }

    private static func makeWorkBuffer(from image: GrayscaleImage) -> [Double] {
        let count = image.width * image.height
        var buffer = [Double](repeating: 255.0, count: count)
        let copyCount = min(count, image.pixels.count)
        for i in 0..<copyCount {
            buffer[i] = Double(image.pixels[i])
        }
        return buffer
    }

    private static func addError(
        _ buffer: inout [Double],
        width: Int,
        height: Int,
        x: Int,
        y: Int,
        delta: Double
    ) {
        guard x >= 0, x < width, y >= 0, y < height else {
            return
        }
        buffer[y * width + x] += delta
    }

    private static func clampToByte(_ value: Double) -> UInt8 {
        guard value.isFinite else {
            return 255
        }
        return UInt8(min(255.0, max(0.0, value.rounded())))
    }
}

/// Configuration for local-background normalization and sharpening of photographed documents.
public struct DocumentScanOptions: Sendable, Equatable, Codable {
    /// Blend strength (`0...1`) of local-mean background shadow removal.
    public var cleanStrength: Double
    /// Contrast multiplier applied around mid-gray (`128`) after background normalization.
    public var contrastBoost: Double
    /// Half-width in pixels of the square window used to estimate local paper brightness.
    public var windowRadius: Int
    /// Applies a light unsharp mask after normalization to keep text edges crisp.
    public var sharpen: Bool

    public init(
        cleanStrength: Double = 0.65,
        contrastBoost: Double = 1.25,
        windowRadius: Int = 15,
        sharpen: Bool = true
    ) {
        self.cleanStrength = cleanStrength
        self.contrastBoost = contrastBoost
        self.windowRadius = windowRadius
        self.sharpen = sharpen
    }
}

/// Enhances photographed receipts, notes, and whiteboards for clean thermal reproduction.
public enum DocumentScanFilter {
    /// Removes uneven shadows in `O(W * H)` using a summed-area table, boosts contrast,
    /// and optionally applies a light unsharp mask.
    public static func enhance(
        _ grayscale: GrayscaleImage,
        options: DocumentScanOptions = .init()
    ) -> GrayscaleImage {
        guard grayscale.width > 0, grayscale.height > 0, !grayscale.pixels.isEmpty else {
            return GrayscaleImage(width: 0, height: 0, pixels: [])
        }

        let width = grayscale.width
        let height = grayscale.height
        let pixelCount = width * height

        let cleanStrength = options.cleanStrength.isFinite
            ? min(1.0, max(0.0, options.cleanStrength))
            : 0.65
        let contrastBoost = options.contrastBoost.isFinite
            ? min(4.0, max(0.5, options.contrastBoost))
            : 1.25
        let radius = max(1, options.windowRadius)

        if cleanStrength == 0.0 && contrastBoost == 1.0 && !options.sharpen {
            return grayscale
        }

        // Int64 summed-area table prevents overflow even on large high-resolution scans.
        let stride = width + 1
        var integral = [Int64](repeating: 0, count: stride * (height + 1))
        for y in 0..<height {
            var rowSum: Int64 = 0
            let srcRow = y * width
            let dstRow = (y + 1) * stride
            let prevRow = y * stride
            for x in 0..<width {
                let idx = srcRow + x
                let sample = idx < grayscale.pixels.count ? Int64(grayscale.pixels[idx]) : 255
                rowSum += sample
                integral[dstRow + x + 1] = integral[prevRow + x + 1] + rowSum
            }
        }

        var normalized = [UInt8](repeating: 255, count: pixelCount)
        let rawWeight = 1.0 - cleanStrength

        for y in 0..<height {
            let y0 = max(0, y - radius)
            let y1 = min(height - 1, y + radius)
            let rowTop = y0 * stride
            let rowBottom = (y1 + 1) * stride
            let dstRow = y * width
            let rowHeight = y1 - y0 + 1

            for x in 0..<width {
                let x0 = max(0, x - radius)
                let x1 = min(width - 1, x + radius)
                let area = Int64(rowHeight * (x1 - x0 + 1))

                let sum =
                    integral[rowBottom + x1 + 1]
                    - integral[rowTop + x1 + 1]
                    - integral[rowBottom + x0]
                    + integral[rowTop + x0]
                let localMean = max(24.0, Double(sum) / Double(max(1, area)))

                let idx = dstRow + x
                let rawValue = idx < grayscale.pixels.count ? Double(grayscale.pixels[idx]) : 255.0
                let divided = min(255.0, (rawValue / localMean) * 255.0)
                let blended = rawValue * rawWeight + divided * cleanStrength
                let contrasted = (blended - 128.0) * contrastBoost + 128.0
                let clamped = min(255.0, max(0.0, contrasted.isNaN ? 128.0 : contrasted))
                normalized[idx] = UInt8(clamped.rounded())
            }
        }

        guard options.sharpen, width >= 3, height >= 3 else {
            return GrayscaleImage(width: width, height: height, pixels: normalized)
        }

        var sharpened = normalized
        let sharpenAmount = 0.5
        for y in 0..<height {
            let upRow = max(0, y - 1) * width
            let curRow = y * width
            let downRow = min(height - 1, y + 1) * width
            for x in 0..<width {
                let leftX = max(0, x - 1)
                let rightX = min(width - 1, x + 1)
                let center = Double(normalized[curRow + x])
                let blur = (
                    center * 4.0
                    + Double(normalized[upRow + x])
                    + Double(normalized[downRow + x])
                    + Double(normalized[curRow + leftX])
                    + Double(normalized[curRow + rightX])
                ) / 8.0
                let value = center + (center - blur) * sharpenAmount
                sharpened[curRow + x] = UInt8(min(255.0, max(0.0, value.rounded())))
            }
        }

        return GrayscaleImage(width: width, height: height, pixels: sharpened)
    }
}
