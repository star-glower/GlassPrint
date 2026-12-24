import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class BannerEngineTests: XCTestCase {

    private func makeSettings(
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial,
        extraFeedLinesBeforeCut: UInt8 = 4,
        codePage: ESCPOSCodePage = .cp437
    ) -> PrinterSettings {
        var settings = PrinterSettings.default
        settings.paperWidth = paperWidth
        settings.autoCut = autoCut
        settings.cutMode = cutMode
        settings.extraFeedLinesBeforeCut = extraFeedLinesBeforeCut
        settings.codePage = codePage
        return settings
    }

    private func dotCounts(in bitmap: MonochromeBitmap) -> (black: Int, white: Int) {
        var black = 0
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width {
                if bitmap.isDotBlack(x: x, y: y) {
                    black += 1
                }
            }
        }
        let total = bitmap.width * bitmap.height
        return (black: black, white: total - black)
    }

    private func containsSequence(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else { return false }
        for index in 0...(haystack.count - needle.count) {
            if Array(haystack[index..<(index + needle.count)]) == needle {
                return true
            }
        }
        return false
    }

    private func containsEnlargedTextCommand(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 3 else { return false }
        for index in 0...(bytes.count - 3) {
            if bytes[index] == 0x1D, bytes[index + 1] == 0x21, bytes[index + 2] != 0x00 {
                return true
            }
        }
        return false
    }

    private func assertValidBitmap(
        _ bitmap: MonochromeBitmap,
        expectedWidth: Int,
        maxHeight: Int = 2400,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(bitmap.width, expectedWidth, file: file, line: line)
        XCTAssertGreaterThan(bitmap.height, 0, file: file, line: line)
        XCTAssertLessThanOrEqual(bitmap.height, maxHeight, file: file, line: line)
        XCTAssertGreaterThanOrEqual(bitmap.bytesPerRow, (expectedWidth + 7) / 8, file: file, line: line)
        XCTAssertEqual(bitmap.packedData.count, bitmap.bytesPerRow * bitmap.height, file: file, line: line)
    }

    func testRenderSidewaysBitmapDimensionsBoundsAndDeterminism() {
        let doc = BannerDocument(
            text: "GLASSPRINT",
            subtitle: "TM-M30 THERMAL BANNER",
            orientation: .sideways,
            decoration: .stars,
            invertColors: false
        )

        let bitmap80 = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: .mm80)
        let bitmap80Repeat = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: .mm80)
        assertValidBitmap(bitmap80, expectedWidth: 576)
        XCTAssertEqual(bitmap80, bitmap80Repeat)

        let bitmap58 = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: .mm58)
        let bitmap58Repeat = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: .mm58)
        assertValidBitmap(bitmap58, expectedWidth: 420)
        XCTAssertEqual(bitmap58, bitmap58Repeat)

        let veryLongDoc = BannerDocument(
            text: String(repeating: "BANNER ", count: 25),
            subtitle: "LONG STRIP CLAMP TEST",
            orientation: .sideways,
            decoration: .stripes,
            invertColors: false
        )
        assertValidBitmap(
            ThermalBannerEngine.renderSidewaysBitmap(document: veryLongDoc, paperWidth: .mm80),
            expectedWidth: 576
        )
        assertValidBitmap(
            ThermalBannerEngine.renderSidewaysBitmap(document: veryLongDoc, paperWidth: .mm58),
            expectedWidth: 420
        )
    }

    func testRenderSidewaysBitmapDrawsBlackDotsForNonEmptyText() {
        let textOnlyDoc = BannerDocument(
            text: "OPEN",
            subtitle: "",
            orientation: .sideways,
            decoration: .clean,
            invertColors: false
        )

        for paperWidth in [PaperWidth.mm80, PaperWidth.mm58] {
            let bitmap = ThermalBannerEngine.renderSidewaysBitmap(document: textOnlyDoc, paperWidth: paperWidth)
            assertValidBitmap(bitmap, expectedWidth: paperWidth.dotWidth)

            let counts = dotCounts(in: bitmap)
            XCTAssertGreaterThan(counts.black, 0, "Expected non-empty text to draw black dots for \(paperWidth)")
            XCTAssertGreaterThan(counts.white, 0, "Expected non-inverted banner to retain white background for \(paperWidth)")
        }

        let defaultBitmap = ThermalBannerEngine.renderSidewaysBitmap(document: BannerDocument(), paperWidth: .mm80)
        assertValidBitmap(defaultBitmap, expectedWidth: 576)
        XCTAssertGreaterThan(dotCounts(in: defaultBitmap).black, 0)
    }

    func testRenderSidewaysBitmapInvertColorsFlipsDotCounts() {
        for paperWidth in [PaperWidth.mm80, PaperWidth.mm58] {
            let normalDoc = BannerDocument(
                text: "FRESH COFFEE",
                subtitle: "READY NOW",
                orientation: .sideways,
                decoration: .stars,
                invertColors: false
            )
            let invertedDoc = BannerDocument(
                text: "FRESH COFFEE",
                subtitle: "READY NOW",
                orientation: .sideways,
                decoration: .stars,
                invertColors: true
            )

            let normal = ThermalBannerEngine.renderSidewaysBitmap(document: normalDoc, paperWidth: paperWidth)
            let inverted = ThermalBannerEngine.renderSidewaysBitmap(document: invertedDoc, paperWidth: paperWidth)

            assertValidBitmap(normal, expectedWidth: paperWidth.dotWidth)
            assertValidBitmap(inverted, expectedWidth: paperWidth.dotWidth)
            XCTAssertEqual(normal.width, inverted.width)
            XCTAssertEqual(normal.height, inverted.height)

            let normalCounts = dotCounts(in: normal)
            let invertedCounts = dotCounts(in: inverted)

            XCTAssertGreaterThan(normalCounts.black, 0)
            XCTAssertGreaterThan(normalCounts.white, 0)
            XCTAssertEqual(invertedCounts.black, normalCounts.white)
            XCTAssertEqual(invertedCounts.white, normalCounts.black)
            XCTAssertNotEqual(normalCounts.black, invertedCounts.black)
            XCTAssertNotEqual(normal.isDotBlack(x: 0, y: 0), inverted.isDotBlack(x: 0, y: 0))
        }
    }

    func testRenderSidewaysBitmapAllDecorationsProduceValidBitmaps() {
        XCTAssertEqual(BannerDecoration.allCases.count, 5)
        XCTAssertEqual(
            Set(BannerDecoration.allCases),
            Set([.clean, .stars, .stripes, .checkered, .arrows])
        )

        for decoration in BannerDecoration.allCases {
            XCTAssertFalse(decoration.id.isEmpty)
            XCTAssertFalse(decoration.displayName.isEmpty)

            let doc = BannerDocument(
                text: "WELCOME",
                subtitle: "OPEN DAILY",
                orientation: .sideways,
                decoration: decoration,
                invertColors: false
            )

            for paperWidth in [PaperWidth.mm80, PaperWidth.mm58] {
                let first = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: paperWidth)
                let second = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: paperWidth)
                assertValidBitmap(first, expectedWidth: paperWidth.dotWidth)
                XCTAssertEqual(first, second)

                let counts = dotCounts(in: first)
                XCTAssertGreaterThan(counts.black, 0, "Decoration \(decoration) produced empty bitmap for \(paperWidth)")
                XCTAssertGreaterThan(counts.white, 0, "Decoration \(decoration) produced solid-black bitmap for \(paperWidth)")
            }
        }
    }

    func testBuildESCPOSSidewaysContainsInitRasterAndRespectsAutoCut() {
        let doc = BannerDocument(
            text: "OPEN",
            subtitle: "WELCOME",
            orientation: .sideways,
            decoration: .stars,
            invertColors: false
        )

        let partialCutBytes: [UInt8] = [0x1D, 0x56, 0x42, 0x00]
        let fullCutBytes: [UInt8] = [0x1D, 0x56, 0x41, 0x00]

        let withPartialCut = Array(ThermalBannerEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm80, autoCut: true, cutMode: .partial)
        ))
        let withFullCut = Array(ThermalBannerEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm80, autoCut: true, cutMode: .full)
        ))
        let withoutCut = Array(ThermalBannerEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm80, autoCut: false, cutMode: .partial)
        ))
        let mm58Bytes = Array(ThermalBannerEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm58, autoCut: true, cutMode: .partial)
        ))

        for buffer in [withPartialCut, withFullCut, withoutCut, mm58Bytes] {
            XCTAssertEqual(Array(buffer.prefix(2)), [0x1B, 0x40], "Expected ESC @ init header")
            XCTAssertTrue(containsSequence(buffer, [0x1D, 0x76, 0x30]), "Expected GS v 0 raster command")
        }

        XCTAssertEqual(Array(withPartialCut.suffix(4)), partialCutBytes)
        XCTAssertEqual(Array(withFullCut.suffix(4)), fullCutBytes)
        XCTAssertEqual(Array(mm58Bytes.suffix(4)), partialCutBytes)
        XCTAssertNotEqual(Array(withoutCut.suffix(4)), partialCutBytes)
        XCTAssertNotEqual(Array(withoutCut.suffix(4)), fullCutBytes)
        XCTAssertGreaterThan(withPartialCut.count, withoutCut.count)
    }

    func testBuildESCPOSStackedContainsInitEnlargedTextAndRespectsAutoCut() {
        let doc = BannerDocument(
            text: "OPEN",
            subtitle: "WELCOME IN",
            orientation: .stacked,
            decoration: .stripes,
            invertColors: false
        )

        let partialCutBytes: [UInt8] = [0x1D, 0x56, 0x42, 0x00]
        let fullCutBytes: [UInt8] = [0x1D, 0x56, 0x41, 0x00]
        let expectedTextBytes = Array("OPEN".utf8)

        let withPartialCut = Array(ThermalBannerEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm80, autoCut: true, cutMode: .partial)
        ))
        let withFullCut = Array(ThermalBannerEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm80, autoCut: true, cutMode: .full)
        ))
        let withoutCut = Array(ThermalBannerEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm80, autoCut: false, cutMode: .partial)
        ))

        for buffer in [withPartialCut, withFullCut, withoutCut] {
            XCTAssertEqual(Array(buffer.prefix(2)), [0x1B, 0x40], "Expected ESC @ init header")
            XCTAssertTrue(containsEnlargedTextCommand(buffer), "Expected GS ! enlarged text command")
            XCTAssertTrue(containsSequence(buffer, expectedTextBytes), "Expected banner text bytes")
        }

        XCTAssertEqual(Array(withPartialCut.suffix(4)), partialCutBytes)
        XCTAssertEqual(Array(withFullCut.suffix(4)), fullCutBytes)
        XCTAssertFalse(containsSequence(withoutCut, [0x1D, 0x56]), "Unexpected GS V cut command when autoCut is false")
        XCTAssertGreaterThan(withPartialCut.count, withoutCut.count)

        let invertedDoc = BannerDocument(
            text: "SALE",
            subtitle: "TODAY",
            orientation: .stacked,
            decoration: .clean,
            invertColors: true
        )
        let invertedBytes = Array(ThermalBannerEngine.buildESCPOS(
            document: invertedDoc,
            settings: makeSettings(paperWidth: .mm58, autoCut: false)
        ))
        XCTAssertEqual(Array(invertedBytes.prefix(2)), [0x1B, 0x40])
        XCTAssertTrue(containsEnlargedTextCommand(invertedBytes))
        XCTAssertTrue(containsSequence(invertedBytes, Array("SALE".utf8)))
        XCTAssertTrue(containsSequence(invertedBytes, [0x1D, 0x42, 0x01]), "Expected GS B 1 inverse command")
    }

    func testBannerDocumentDefaultsAndOrientationCases() {
        XCTAssertEqual(Set(BannerOrientation.allCases), Set([.sideways, .stacked]))
        for orientation in BannerOrientation.allCases {
            XCTAssertFalse(orientation.id.isEmpty)
            XCTAssertFalse(orientation.displayName.isEmpty)
        }

        let defaultDoc = BannerDocument()
        XCTAssertEqual(defaultDoc.text, "GLASSPRINT")
        XCTAssertEqual(defaultDoc.subtitle, "TM-m30 THERMAL BANNER")
        XCTAssertEqual(defaultDoc.orientation, .sideways)
        XCTAssertEqual(defaultDoc.decoration, .stars)
        XCTAssertFalse(defaultDoc.invertColors)
    }
}
