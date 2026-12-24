import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class DitheringAndRasterTests: XCTestCase {

    func testFromRGBABlendsAlphaOverWhiteAndConvertsBlackWhite() {
        // 4 pixels in 1 row:
        // 0: pure black opaque, 1: pure white opaque, 2: transparent black (over white -> white), 3: 50% alpha black
        let rgba: [UInt8] = [
            0, 0, 0, 255,
            255, 255, 255, 255,
            0, 0, 0, 0,
            0, 0, 0, 128,
        ]
        let gray = DitheringEngine.fromRGBA(width: 4, height: 1, rgba: rgba)
        XCTAssertEqual(gray.width, 4)
        XCTAssertEqual(gray.height, 1)
        XCTAssertEqual(gray.pixels.count, 4)
        XCTAssertEqual(gray.pixels[0], 0)
        XCTAssertEqual(gray.pixels[1], 255)
        XCTAssertEqual(gray.pixels[2], 255)
        XCTAssertTrue((125...130).contains(gray.pixels[3]), "Expected ~127 for 50% alpha black over white, got \(gray.pixels[3])")
    }

    func testFromRGBARec601Luminance() {
        let rgba: [UInt8] = [
            255, 0, 0, 255,
            0, 255, 0, 255,
            0, 0, 255, 255,
        ]
        let gray = DitheringEngine.fromRGBA(width: 3, height: 1, rgba: rgba)
        XCTAssertTrue((75...77).contains(gray.pixels[0]), "Red luminance ~76, got \(gray.pixels[0])")
        XCTAssertTrue((149...151).contains(gray.pixels[1]), "Green luminance ~150, got \(gray.pixels[1])")
        XCTAssertTrue((28...30).contains(gray.pixels[2]), "Blue luminance ~29, got \(gray.pixels[2])")
    }

    func testResizePreservesAspectRatioAndClampsTargetWidth() {
        let wide = GrayscaleImage(width: 200, height: 100, pixels: Array(repeating: 120, count: 200 * 100))
        let shrunk = DitheringEngine.resize(wide, targetWidth: 100)
        XCTAssertEqual(shrunk.width, 100)
        XCTAssertEqual(shrunk.height, 50)
        XCTAssertEqual(shrunk.pixels.count, 5000)

        let tall = GrayscaleImage(width: 100, height: 200, pixels: Array(repeating: 200, count: 100 * 200))
        let shrunkTall = DitheringEngine.resize(tall, targetWidth: 50)
        XCTAssertEqual(shrunkTall.width, 50)
        XCTAssertEqual(shrunkTall.height, 100)

        let clampedZero = DitheringEngine.resize(wide, targetWidth: 0)
        XCTAssertGreaterThanOrEqual(clampedZero.width, 1)
        XCTAssertGreaterThanOrEqual(clampedZero.height, 1)
        XCTAssertEqual(clampedZero.pixels.count, clampedZero.width * clampedZero.height)
    }

    func testAdjustBrightnessContrastAndInvert() {
        let input = GrayscaleImage(width: 5, height: 1, pixels: [0, 64, 128, 192, 255])

        let identity = DitheringEngine.adjust(input, options: ImageAdjustmentOptions())
        XCTAssertEqual(identity.pixels, input.pixels)

        let brighter = DitheringEngine.adjust(input, options: ImageAdjustmentOptions(brightness: 0.25))
        XCTAssertGreaterThan(brighter.pixels[2], input.pixels[2])
        XCTAssertEqual(brighter.pixels[4], 255)

        let darker = DitheringEngine.adjust(input, options: ImageAdjustmentOptions(brightness: -0.25))
        XCTAssertLessThan(darker.pixels[2], input.pixels[2])
        XCTAssertEqual(darker.pixels[0], 0)

        let highContrast = DitheringEngine.adjust(input, options: ImageAdjustmentOptions(contrast: 2.0))
        XCTAssertLessThan(highContrast.pixels[1], input.pixels[1])
        XCTAssertGreaterThan(highContrast.pixels[3], input.pixels[3])

        let inverted = DitheringEngine.adjust(input, options: ImageAdjustmentOptions(invert: true))
        XCTAssertEqual(inverted.pixels, [255, 191, 127, 63, 0])
    }

    func testDitheringSolidBlackAndSolidWhiteAcrossAllAlgorithms() {
        let width = 32
        let height = 16
        let black = GrayscaleImage(width: width, height: height, pixels: Array(repeating: 0, count: width * height))
        let white = GrayscaleImage(width: width, height: height, pixels: Array(repeating: 255, count: width * height))

        for algorithm in DitheringAlgorithm.allCases {
            let blackBitmap = DitheringEngine.dither(black, algorithm: algorithm)
            let whiteBitmap = DitheringEngine.dither(white, algorithm: algorithm)
            for y in 0..<height {
                for x in 0..<width {
                    XCTAssertTrue(blackBitmap.isDotBlack(x: x, y: y), "\(algorithm) failed solid black at (\(x),\(y))")
                    XCTAssertFalse(whiteBitmap.isDotBlack(x: x, y: y), "\(algorithm) failed solid white at (\(x),\(y))")
                }
            }
        }
    }

    func testDitheringMidGrayProducesAlternatingDots() {
        let width = 32
        let height = 32
        let midGray = GrayscaleImage(width: width, height: height, pixels: Array(repeating: 127, count: width * height))

        // Uniform 50% gray with Floyd-Steinberg and Atkinson must dither to mixed dots.
        for algorithm in [DitheringAlgorithm.floydSteinberg, DitheringAlgorithm.atkinson] {
            let bitmap = DitheringEngine.dither(midGray, algorithm: algorithm)
            var blackCount = 0
            var transitions = 0
            for y in 0..<height {
                for x in 0..<width {
                    let isBlack = bitmap.isDotBlack(x: x, y: y)
                    if isBlack { blackCount += 1 }
                    if x > 0 && isBlack != bitmap.isDotBlack(x: x - 1, y: y) {
                        transitions += 1
                    }
                }
            }
            let total = width * height
            XCTAssertGreaterThan(blackCount, 0, "\(algorithm) produced all-white on 50% gray")
            XCTAssertLessThan(blackCount, total, "\(algorithm) produced all-black on 50% gray")
            XCTAssertGreaterThan(transitions, total / 4, "\(algorithm) did not alternate dots on 50% gray")
        }

        // Mid-gray gradient (0..255) across all 3 algorithms (including threshold).
        var gradientPixels: [UInt8] = []
        gradientPixels.reserveCapacity(width * height)
        for _ in 0..<height {
            for x in 0..<width {
                gradientPixels.append(UInt8((x * 255) / (width - 1)))
            }
        }
        let gradient = GrayscaleImage(width: width, height: height, pixels: gradientPixels)
        for algorithm in DitheringAlgorithm.allCases {
            let bitmap = DitheringEngine.dither(gradient, algorithm: algorithm)
            let total = width * height
            var blackCount = 0
            for y in 0..<height {
                for x in 0..<width {
                    if bitmap.isDotBlack(x: x, y: y) { blackCount += 1 }
                }
            }
            XCTAssertGreaterThan(blackCount, total / 4, "\(algorithm) produced too few black dots on gradient")
            XCTAssertLessThan(blackCount, (total * 3) / 4, "\(algorithm) produced too many black dots on gradient")
        }
    }

    func testMSBFirstBitPackingFor80mmAnd58mm() {
        // Explicit MSB-first pattern: byte 0 = 0b1010_0001 (0xA1), byte 1 = 0b1000_0000 (0x80)
        let manual = MonochromeBitmap(width: 16, height: 1, bytesPerRow: 2, packedData: Data([0xA1, 0x80]))
        XCTAssertTrue(manual.isDotBlack(x: 0, y: 0))
        XCTAssertFalse(manual.isDotBlack(x: 1, y: 0))
        XCTAssertTrue(manual.isDotBlack(x: 2, y: 0))
        XCTAssertFalse(manual.isDotBlack(x: 3, y: 0))
        XCTAssertFalse(manual.isDotBlack(x: 6, y: 0))
        XCTAssertTrue(manual.isDotBlack(x: 7, y: 0))
        XCTAssertTrue(manual.isDotBlack(x: 8, y: 0))
        XCTAssertFalse(manual.isDotBlack(x: 9, y: 0))
        XCTAssertFalse(manual.isDotBlack(x: -1, y: 0))
        XCTAssertFalse(manual.isDotBlack(x: 16, y: 0))
        XCTAssertFalse(manual.isDotBlack(x: 0, y: 1))

        // 80mm: 576 dots -> 72 bytes/row exact
        let img80 = GrayscaleImage(
            width: PaperWidth.mm80.dotWidth,
            height: 2,
            pixels: Array(repeating: 0, count: PaperWidth.mm80.dotWidth * 2)
        )
        let bmp80 = DitheringEngine.dither(img80, algorithm: .threshold)
        XCTAssertEqual(bmp80.bytesPerRow, 72)
        XCTAssertEqual(bmp80.packedData.count, 72 * 2)
        XCTAssertEqual(bmp80.packedData.first, 0xFF)

        // 58mm: 420 dots -> 53 bytes/row (420 % 8 == 4 used bits in last byte, 4 trailing bits 0)
        let img58 = GrayscaleImage(
            width: PaperWidth.mm58.dotWidth,
            height: 1,
            pixels: Array(repeating: 0, count: PaperWidth.mm58.dotWidth)
        )
        let bmp58 = DitheringEngine.dither(img58, algorithm: .threshold)
        XCTAssertEqual(bmp58.bytesPerRow, 53)
        XCTAssertEqual(bmp58.packedData.count, 53)
        XCTAssertEqual(Array(bmp58.packedData)[52], 0xF0)
    }

    func testRasterEncoderGSv0HeaderAndEmptyBitmap() {
        let emptyWidth = MonochromeBitmap(width: 0, height: 10, bytesPerRow: 0, packedData: Data())
        XCTAssertEqual(RasterEncoder.encodeGSv0(bitmap: emptyWidth), Data())

        let emptyHeight = MonochromeBitmap(width: 16, height: 0, bytesPerRow: 2, packedData: Data())
        XCTAssertEqual(RasterEncoder.encodeGSv0(bitmap: emptyHeight), Data())

        // 2 bytes/row x 3 rows in quadruple mode (m = 3)
        let payload: [UInt8] = [0xAA, 0x55, 0xFF, 0x00, 0x0F, 0xF0]
        let bitmap = MonochromeBitmap(width: 16, height: 3, bytesPerRow: 2, packedData: Data(payload))
        let encoded = Array(RasterEncoder.encodeGSv0(bitmap: bitmap, mode: .quadruple, maxBandHeight: 256))
        XCTAssertEqual(encoded, [0x1D, 0x76, 0x30, 0x03, 0x02, 0x00, 0x03, 0x00] + payload)
    }

    func testRasterEncoderBandSlicingFor600Rows() {
        let bytesPerRow = 72
        let height = 600
        var rowData = Data()
        rowData.reserveCapacity(bytesPerRow * height)
        for row in 0..<height {
            rowData.append(contentsOf: Array(repeating: UInt8(row & 0xFF), count: bytesPerRow))
        }
        let bitmap = MonochromeBitmap(width: 576, height: height, bytesPerRow: bytesPerRow, packedData: rowData)

        let encoded = Array(RasterEncoder.encodeGSv0(bitmap: bitmap, mode: .normal, maxBandHeight: 256))
        let expectedBands = [256, 256, 88]
        var cursor = 0
        var sourceRow = 0

        for bandHeight in expectedBands {
            XCTAssertLessThanOrEqual(cursor + 8, encoded.count)
            let header = Array(encoded[cursor..<(cursor + 8)])
            XCTAssertEqual(
                header,
                [
                    0x1D, 0x76, 0x30, 0x00,
                    UInt8(bytesPerRow & 0xFF), UInt8((bytesPerRow >> 8) & 0xFF),
                    UInt8(bandHeight & 0xFF), UInt8((bandHeight >> 8) & 0xFF),
                ]
            )
            cursor += 8
            let bandBytes = bandHeight * bytesPerRow
            let expectedSlice = Array(rowData[(sourceRow * bytesPerRow)..<((sourceRow + bandHeight) * bytesPerRow)])
            XCTAssertEqual(Array(encoded[cursor..<(cursor + bandBytes)]), expectedSlice)
            cursor += bandBytes
            sourceRow += bandHeight
        }
        XCTAssertEqual(cursor, encoded.count)

        // Defensive maxBandHeight clamp
        let singleByteBmp = MonochromeBitmap(width: 8, height: 2, bytesPerRow: 1, packedData: Data([0x01, 0x02]))
        let clamped = Array(RasterEncoder.encodeGSv0(bitmap: singleByteBmp, maxBandHeight: 0))
        XCTAssertEqual(clamped.count, 2 * (8 + 1))
    }

    func testBayer4x4AndSierraLiteMidGrayMixedDots() {
        let width = 32
        let height = 32
        let midGray = GrayscaleImage(width: width, height: height, pixels: Array(repeating: 127, count: width * height))
        let total = width * height

        for algorithm in [DitheringAlgorithm.bayer4x4, DitheringAlgorithm.sierraLite] {
            let bitmap = DitheringEngine.dither(midGray, algorithm: algorithm)
            var blackCount = 0
            var transitions = 0
            for y in 0..<height {
                for x in 0..<width {
                    let isBlack = bitmap.isDotBlack(x: x, y: y)
                    if isBlack { blackCount += 1 }
                    if x > 0 && isBlack != bitmap.isDotBlack(x: x - 1, y: y) {
                        transitions += 1
                    }
                }
            }
            XCTAssertGreaterThan(blackCount, 0, "\(algorithm) produced all-white on mid-gray")
            XCTAssertLessThan(blackCount, total, "\(algorithm) produced all-black on mid-gray")
            XCTAssertGreaterThan(transitions, total / 4, "\(algorithm) did not mix dots across mid-gray")
        }
    }

    func testImageAdjustmentOptionsGammaBackwardsCompatibleDecoding() throws {
        let legacyJSON = Data(#"{"brightness":0.1,"contrast":1.2,"threshold":140,"invert":true}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(ImageAdjustmentOptions.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.brightness, 0.1, accuracy: 0.0001)
        XCTAssertEqual(decodedLegacy.contrast, 1.2, accuracy: 0.0001)
        XCTAssertEqual(decodedLegacy.threshold, 140)
        XCTAssertTrue(decodedLegacy.invert)
        XCTAssertEqual(decodedLegacy.gamma, 1.0, accuracy: 0.0001)

        let explicit = ImageAdjustmentOptions(brightness: 0.0, contrast: 1.0, threshold: 128, invert: false, gamma: 1.5)
        let roundTripped = try JSONDecoder().decode(ImageAdjustmentOptions.self, from: JSONEncoder().encode(explicit))
        XCTAssertEqual(roundTripped, explicit)
    }

    func testGammaCurveDarkensMidtonesAt1_5() {
        let input = GrayscaleImage(width: 3, height: 1, pixels: [0, 128, 255])
        let darkened = DitheringEngine.adjust(input, options: ImageAdjustmentOptions(gamma: 1.5))
        XCTAssertEqual(darkened.pixels[0], 0)
        XCTAssertLessThan(darkened.pixels[1], 128)
        XCTAssertTrue((89...93).contains(darkened.pixels[1]), "Expected ~91 at gamma 1.5 for midtone 128, got \(darkened.pixels[1])")
        XCTAssertEqual(darkened.pixels[2], 255)

        let lightened = DitheringEngine.adjust(input, options: ImageAdjustmentOptions(gamma: 0.5))
        XCTAssertGreaterThan(lightened.pixels[1], 128)
    }

    func testRotate90ClockwiseExactPixelMapping() {
        // 3x2:
        // row 0: 10, 20, 30
        // row 1: 40, 50, 60
        let input = GrayscaleImage(width: 3, height: 2, pixels: [10, 20, 30, 40, 50, 60])
        let rotated = DitheringEngine.rotate90Clockwise(input)
        // Expected 2x3:
        // row 0: 40, 10
        // row 1: 50, 20
        // row 2: 60, 30
        XCTAssertEqual(rotated.width, 2)
        XCTAssertEqual(rotated.height, 3)
        XCTAssertEqual(rotated.pixels, [40, 10, 50, 20, 60, 30])

        let fullTurn = DitheringEngine.rotate90Clockwise(
            DitheringEngine.rotate90Clockwise(
                DitheringEngine.rotate90Clockwise(rotated)
            )
        )
        XCTAssertEqual(fullTurn, input)

        let empty = GrayscaleImage(width: 0, height: 0, pixels: [])
        XCTAssertEqual(DitheringEngine.rotate90Clockwise(empty), empty)
    }
}
