import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class DocumentScanFilterTests: XCTestCase {

    private func variance(of values: [UInt8]) -> Double {
        guard !values.isEmpty else { return 0 }
        let mean = values.reduce(0.0) { $0 + Double($1) } / Double(values.count)
        return values.reduce(0.0) { acc, value in
            let diff = Double(value) - mean
            return acc + diff * diff
        } / Double(values.count)
    }

    private func mean(of values: [UInt8]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0.0) { $0 + Double($1) } / Double(values.count)
    }

    func testEnhanceNormalizesUnevenShadowGradient() {
        let width = 64
        let height = 32
        var pixels = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                // Smooth shadow slope from 80 on the left to 240 on the right.
                let value = 80.0 + (Double(x) / Double(width - 1)) * 160.0
                pixels[y * width + x] = UInt8(value.rounded())
            }
        }
        let input = GrayscaleImage(width: width, height: height, pixels: pixels)
        let options = DocumentScanOptions(
            cleanStrength: 0.9,
            contrastBoost: 1.0,
            windowRadius: 10,
            sharpen: false
        )

        let output = DocumentScanFilter.enhance(input, options: options)
        XCTAssertEqual(output.width, width)
        XCTAssertEqual(output.height, height)
        XCTAssertEqual(output.pixels.count, width * height)

        let inputVariance = variance(of: input.pixels)
        let outputVariance = variance(of: output.pixels)
        XCTAssertLessThan(
            outputVariance,
            inputVariance * 0.10,
            "Expected shadow normalization to flatten variance (in: \(inputVariance), out: \(outputVariance))"
        )

        // Compare interior left vs right background strips where the radius-10 window is symmetric.
        let leftSamples = (8..<24).flatMap { y in (12..<20).map { x in output.pixels[y * width + x] } }
        let rightSamples = (8..<24).flatMap { y in (44..<52).map { x in output.pixels[y * width + x] } }
        let rawLeftMean = mean(of: (8..<24).flatMap { y in (12..<20).map { x in input.pixels[y * width + x] } })
        let rawRightMean = mean(of: (8..<24).flatMap { y in (44..<52).map { x in input.pixels[y * width + x] } })
        XCTAssertLessThan(abs(mean(of: leftSamples) - mean(of: rightSamples)), (rawRightMean - rawLeftMean) * 0.2)
        XCTAssertGreaterThan(mean(of: leftSamples), 220.0)
    }

    func testEnhanceContrastBoostIncreasesTextBackgroundSeparation() {
        let width = 48
        let height = 48
        var pixels = [UInt8](repeating: 200, count: width * height)
        // Dark rectangular stroke representing printed text on gray paper.
        for y in 20..<28 {
            for x in 20..<28 {
                pixels[y * width + x] = 110
            }
        }
        let input = GrayscaleImage(width: width, height: height, pixels: pixels)

        let gentle = DocumentScanFilter.enhance(
            input,
            options: DocumentScanOptions(cleanStrength: 0.65, contrastBoost: 1.0, windowRadius: 12, sharpen: false)
        )
        let boosted = DocumentScanFilter.enhance(
            input,
            options: DocumentScanOptions(cleanStrength: 0.65, contrastBoost: 2.0, windowRadius: 12, sharpen: false)
        )

        func separation(in image: GrayscaleImage) -> Double {
            let bg = (2..<10).flatMap { y in (2..<10).map { x in image.pixels[y * width + x] } }
            let ink = (21..<27).flatMap { y in (21..<27).map { x in image.pixels[y * width + x] } }
            return mean(of: bg) - mean(of: ink)
        }

        XCTAssertGreaterThan(separation(in: boosted), separation(in: gentle))
    }

    func testEnhanceSharpenToggleProducesValidPixelsAndEnhancesEdges() {
        let width = 24
        let height = 24
        var pixels = [UInt8](repeating: 220, count: width * height)
        for y in 0..<height {
            for x in 0..<(width / 2) {
                pixels[y * width + x] = 60
            }
        }
        let input = GrayscaleImage(width: width, height: height, pixels: pixels)

        let unsharpened = DocumentScanFilter.enhance(
            input,
            options: DocumentScanOptions(cleanStrength: 0.35, contrastBoost: 1.0, windowRadius: 6, sharpen: false)
        )
        let sharpened = DocumentScanFilter.enhance(
            input,
            options: DocumentScanOptions(cleanStrength: 0.35, contrastBoost: 1.0, windowRadius: 6, sharpen: true)
        )

        XCTAssertEqual(unsharpened.width, width)
        XCTAssertEqual(unsharpened.height, height)
        XCTAssertEqual(sharpened.width, width)
        XCTAssertEqual(sharpened.height, height)
        XCTAssertEqual(sharpened.pixels.count, width * height)
        XCTAssertNotEqual(sharpened.pixels, unsharpened.pixels)

        // Pixels directly across the vertical step edge should increase contrast when sharpened.
        let edgeLeftUnsharp = unsharpened.pixels[12 * width + 11]
        let edgeRightUnsharp = unsharpened.pixels[12 * width + 12]
        let edgeLeftSharp = sharpened.pixels[12 * width + 11]
        let edgeRightSharp = sharpened.pixels[12 * width + 12]
        XCTAssertGreaterThan(
            Int(edgeRightSharp) - Int(edgeLeftSharp),
            Int(edgeRightUnsharp) - Int(edgeLeftUnsharp)
        )
    }

    func testEnhanceIdentityOptionsReturnsInputUnchanged() {
        let input = GrayscaleImage(width: 4, height: 3, pixels: [10, 40, 90, 130, 170, 200, 220, 250, 0, 128, 255, 64])
        let output = DocumentScanFilter.enhance(
            input,
            options: DocumentScanOptions(cleanStrength: 0.0, contrastBoost: 1.0, windowRadius: 5, sharpen: false)
        )
        XCTAssertEqual(output, input)
    }

    func testEnhanceEmptyTinyAndMalformedInputsNeverCrash() {
        let empty = GrayscaleImage(width: 0, height: 0, pixels: [])
        XCTAssertEqual(DocumentScanFilter.enhance(empty), empty)

        let zeroWidth = GrayscaleImage(width: 0, height: 5, pixels: [])
        XCTAssertEqual(DocumentScanFilter.enhance(zeroWidth), empty)

        let zeroHeight = GrayscaleImage(width: 5, height: 0, pixels: [])
        XCTAssertEqual(DocumentScanFilter.enhance(zeroHeight), empty)

        let missingPixels = GrayscaleImage(width: 4, height: 4, pixels: [])
        XCTAssertEqual(DocumentScanFilter.enhance(missingPixels), empty)

        let single = GrayscaleImage(width: 1, height: 1, pixels: [120])
        let singleOut = DocumentScanFilter.enhance(single, options: DocumentScanOptions(sharpen: true))
        XCTAssertEqual(singleOut.width, 1)
        XCTAssertEqual(singleOut.height, 1)
        XCTAssertEqual(singleOut.pixels.count, 1)

        let tiny2x2 = GrayscaleImage(width: 2, height: 2, pixels: [20, 100, 180, 240])
        let tiny2x2Out = DocumentScanFilter.enhance(tiny2x2, options: DocumentScanOptions(windowRadius: 0, sharpen: true))
        XCTAssertEqual(tiny2x2Out.width, 2)
        XCTAssertEqual(tiny2x2Out.height, 2)
        XCTAssertEqual(tiny2x2Out.pixels.count, 4)

        let strip3x1 = GrayscaleImage(width: 3, height: 1, pixels: [50, 150, 250])
        let strip3x1Out = DocumentScanFilter.enhance(strip3x1, options: DocumentScanOptions(sharpen: true))
        XCTAssertEqual(strip3x1Out.width, 3)
        XCTAssertEqual(strip3x1Out.height, 1)
        XCTAssertEqual(strip3x1Out.pixels.count, 3)

        let shortBuffer = GrayscaleImage(width: 4, height: 4, pixels: [50, 100])
        let shortOut = DocumentScanFilter.enhance(
            shortBuffer,
            options: DocumentScanOptions(cleanStrength: .nan, contrastBoost: .infinity, windowRadius: -3, sharpen: true)
        )
        XCTAssertEqual(shortOut.width, 4)
        XCTAssertEqual(shortOut.height, 4)
        XCTAssertEqual(shortOut.pixels.count, 16)
    }

    func testEnhanceIsDeterministic() {
        let width = 32
        let height = 24
        var pixels = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                pixels[y * width + x] = UInt8((x * 7 + y * 5) % 256)
            }
        }
        let input = GrayscaleImage(width: width, height: height, pixels: pixels)
        let options = DocumentScanOptions(cleanStrength: 0.7, contrastBoost: 1.4, windowRadius: 7, sharpen: true)

        let first = DocumentScanFilter.enhance(input, options: options)
        let second = DocumentScanFilter.enhance(input, options: options)
        XCTAssertEqual(first, second)
    }
}
