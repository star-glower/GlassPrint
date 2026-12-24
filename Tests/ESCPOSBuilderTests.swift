import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class ESCPOSBuilderTests: XCTestCase {

    func testPaperWidthConstants() {
        XCTAssertEqual(PaperWidth.mm80.dotWidth, 576)
        XCTAssertEqual(PaperWidth.mm80.byteWidth, 72)
        XCTAssertEqual(PaperWidth.mm80.charactersPerLineFontA, 48)
        XCTAssertEqual(PaperWidth.mm80.charactersPerLineFontB, 64)
        XCTAssertEqual(PaperWidth.mm80.millimeterWidth, 80)

        XCTAssertEqual(PaperWidth.mm58.dotWidth, 420)
        XCTAssertEqual(PaperWidth.mm58.byteWidth, 53)
        XCTAssertEqual(PaperWidth.mm58.charactersPerLineFontA, 35)
        XCTAssertEqual(PaperWidth.mm58.charactersPerLineFontB, 46)
        XCTAssertEqual(PaperWidth.mm58.millimeterWidth, 58)
    }

    func testInitializeCommand() {
        let data = ESCPOSBuilder.build { builder in
            builder.initialize()
        }
        XCTAssertEqual(Array(data), [0x1B, 0x40])
    }

    func testCodePageCommands() {
        var builder = ESCPOSBuilder(paperWidth: .mm80)

        builder.codePage(.utf8)
        XCTAssertEqual(builder.currentCodePage, .utf8)
        XCTAssertEqual(Array(builder.build()), [0x1C, 0x28, 0x43, 0x02, 0x00, 0x30, 0x02])

        let cp437 = ESCPOSBuilder.build { b in
            b.codePage(.cp437)
        }
        XCTAssertEqual(Array(cp437), [0x1B, 0x74, 0x00])

        let wpc1252 = ESCPOSBuilder.build { b in
            b.codePage(.wpc1252)
        }
        XCTAssertEqual(Array(wpc1252), [0x1B, 0x74, 0x10])

        let cp858 = ESCPOSBuilder.build { b in
            b.codePage(.cp858)
        }
        XCTAssertEqual(Array(cp858), [0x1B, 0x74, 0x13])
    }

    func testFormattingCommands() {
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.alignment(.left) }), [0x1B, 0x61, 0x00])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.alignment(.center) }), [0x1B, 0x61, 0x01])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.alignment(.right) }), [0x1B, 0x61, 0x02])

        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.font(.fontA) }), [0x1B, 0x4D, 0x00])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.font(.fontB) }), [0x1B, 0x4D, 0x01])

        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.bold(true) }), [0x1B, 0x45, 0x01])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.bold(false) }), [0x1B, 0x45, 0x00])

        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.underline(.none) }), [0x1B, 0x2D, 0x00])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.underline(.single) }), [0x1B, 0x2D, 0x01])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.underline(.double) }), [0x1B, 0x2D, 0x02])

        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.inverse(true) }), [0x1D, 0x42, 0x01])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.inverse(false) }), [0x1D, 0x42, 0x00])

        XCTAssertEqual(
            Array(ESCPOSBuilder.build { $0.textSize(width: .x2, height: .x3) }),
            [0x1D, 0x21, 0x12]
        )
        XCTAssertEqual(
            Array(ESCPOSBuilder.build { $0.textSize(width: .x1, height: .x1) }),
            [0x1D, 0x21, 0x00]
        )
        XCTAssertEqual(
            Array(ESCPOSBuilder.build { $0.textSize(width: .x4, height: .x4) }),
            [0x1D, 0x21, 0x33]
        )

        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.defaultLineSpacing() }), [0x1B, 0x32])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.lineSpacing(30) }), [0x1B, 0x33, 30])
    }

    func testFeedCutCashDrawerAndRawCommands() {
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.feed(lines: 0) }), [0x1B, 0x64, 0x00])
        XCTAssertEqual(Array(ESCPOSBuilder.build { $0.feed(lines: 4) }), [0x1B, 0x64, 0x04])

        XCTAssertEqual(
            Array(ESCPOSBuilder.build { $0.cut(mode: .partial, feedMotionUnits: 0) }),
            [0x1D, 0x56, 0x42, 0x00]
        )
        XCTAssertEqual(
            Array(ESCPOSBuilder.build { $0.cut(mode: .full, feedMotionUnits: 3) }),
            [0x1D, 0x56, 0x41, 0x03]
        )

        XCTAssertEqual(
            Array(ESCPOSBuilder.build { $0.openCashDrawer(pin: .pin2, onTimeUnits: 25, offTimeUnits: 250) }),
            [0x1B, 0x70, 0x00, 0x19, 0xFA]
        )
        XCTAssertEqual(
            Array(ESCPOSBuilder.build { $0.openCashDrawer(pin: .pin5, onTimeUnits: 10, offTimeUnits: 100) }),
            [0x1B, 0x70, 0x01, 0x0A, 0x64]
        )

        let rawData = ESCPOSBuilder.build { b in
            b.raw([0xAA, 0xBB])
            b.raw(Data([0xCC, 0xDD]))
        }
        XCTAssertEqual(Array(rawData), [0xAA, 0xBB, 0xCC, 0xDD])
    }

    func testWordWrap80mmAnd58mm() {
        let sample = "Thermal receipt printers wrap words cleanly at column boundaries without clipping text."

        let wrapped80 = TextLayoutEngine.wrap(sample, maxColumns: PaperWidth.mm80.charactersPerLineFontA)
        XCTAssertGreaterThan(wrapped80.count, 1)
        for line in wrapped80 {
            XCTAssertLessThanOrEqual(line.count, 48, "Line exceeded 80mm Font A width: \(line)")
        }
        XCTAssertEqual(wrapped80.joined(separator: " "), sample)

        let wrapped58 = TextLayoutEngine.wrap(sample, maxColumns: PaperWidth.mm58.charactersPerLineFontA)
        XCTAssertGreaterThan(wrapped58.count, wrapped80.count)
        for line in wrapped58 {
            XCTAssertLessThanOrEqual(line.count, 35, "Line exceeded 58mm Font A width: \(line)")
        }
        XCTAssertEqual(wrapped58.joined(separator: " "), sample)
    }

    func testWordWrapEdgeCases() {
        let exact = String(repeating: "A", count: 35)
        XCTAssertEqual(TextLayoutEngine.wrap(exact, maxColumns: 35), [exact])

        let overlongWord = String(repeating: "W", count: 50)
        let broken = TextLayoutEngine.wrap(overlongWord, maxColumns: 20)
        XCTAssertEqual(broken, [
            String(repeating: "W", count: 20),
            String(repeating: "W", count: 20),
            String(repeating: "W", count: 10),
        ])

        let multiline = "First line\n\nThird line"
        let wrappedMultiline = TextLayoutEngine.wrap(multiline, maxColumns: 35)
        XCTAssertEqual(wrappedMultiline, ["First line", "", "Third line"])
    }

    func testFormatColumnsAndHorizontalRule() {
        let row = TextLayoutEngine.formatColumns(left: "Espresso", right: "$3.50", totalColumns: 20)
        XCTAssertEqual(row.count, 20)
        XCTAssertTrue(row.hasPrefix("Espresso"))
        XCTAssertTrue(row.hasSuffix("$3.50"))
        XCTAssertEqual(row, "Espresso       $3.50")

        let dotted = TextLayoutEngine.formatColumns(left: "Tea", right: "$2.00", totalColumns: 12, fillChar: ".")
        XCTAssertEqual(dotted, "Tea....$2.00")

        let overflow = TextLayoutEngine.formatColumns(left: "Very Long Item Name Here", right: "$99.99", totalColumns: 15)
        XCTAssertTrue(overflow.contains("$99.99"))

        XCTAssertEqual(
            TextLayoutEngine.horizontalRule(columns: PaperWidth.mm80.charactersPerLineFontA),
            String(repeating: "-", count: 48)
        )
        XCTAssertEqual(
            TextLayoutEngine.horizontalRule(columns: PaperWidth.mm58.charactersPerLineFontA, character: "="),
            String(repeating: "=", count: 35)
        )
    }

    func testParseMarkdownLite() {
        let markdown = """
        # Morning Order
        **Priority**

        - [ ] Grind beans
        - [x] Steam milk
        - Add cinnamon
        Total :: $6.50
        Tax | $0.50
        ---
        Thank you for visiting!
        """

        let blocks = TextLayoutEngine.parseMarkdownLite(markdown)
        XCTAssertTrue(blocks.contains(.heading("Morning Order")))
        XCTAssertTrue(blocks.contains(.boldLine("Priority")))
        XCTAssertTrue(blocks.contains(.blankLine))
        XCTAssertTrue(blocks.contains(.checklistItem(text: "Grind beans", isChecked: false)))
        XCTAssertTrue(blocks.contains(.checklistItem(text: "Steam milk", isChecked: true)))
        XCTAssertTrue(blocks.contains(.bulletItem("Add cinnamon")))
        XCTAssertTrue(blocks.contains(.keyValue(left: "Total", right: "$6.50")))
        XCTAssertTrue(blocks.contains(.keyValue(left: "Tax", right: "$0.50")))
        XCTAssertTrue(blocks.contains(.divider))
        XCTAssertTrue(blocks.contains(.paragraph("Thank you for visiting!")))
    }

    func testEncodeTextAndBuilderLineHelpers() {
        let ascii = TextLayoutEngine.encodeText("Hello", codePage: .cp437)
        XCTAssertEqual(Array(ascii), Array("Hello".utf8))

        let utf8Sample = "Cafe €"
        let utf8Bytes = TextLayoutEngine.encodeText(utf8Sample, codePage: .utf8)
        XCTAssertEqual(Array(utf8Bytes), Array(utf8Sample.utf8))

        let cp1252Euro = TextLayoutEngine.encodeText("€", codePage: .wpc1252)
        XCTAssertEqual(Array(cp1252Euro), [0x80])

        let cp858Euro = TextLayoutEngine.encodeText("€", codePage: .cp858)
        XCTAssertEqual(Array(cp858Euro), [0xD5])

        let built = ESCPOSBuilder.build(paperWidth: .mm58) { b in
            b.initialize()
            b.line("Hi", wrap: false)
            b.columns(left: "A", right: "B")
            b.horizontalRule(character: "-")
            b.markdownLite("# Head\n- [x] Done\nKey: Val\n---")
        }
        let bytes = Array(built)
        XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40])
        XCTAssertTrue(bytes.contains(0x0A))
    }

    func testPrintDarknessGammaValues() {
        XCTAssertEqual(PrintDarkness.allCases.count, 4)
        XCTAssertEqual(PrintDarkness.light.gammaValue, 0.80, accuracy: 0.0001)
        XCTAssertEqual(PrintDarkness.normal.gammaValue, 1.0, accuracy: 0.0001)
        XCTAssertEqual(PrintDarkness.dark.gammaValue, 1.25, accuracy: 0.0001)
        XCTAssertEqual(PrintDarkness.extraCrisp.gammaValue, 1.55, accuracy: 0.0001)
        for level in PrintDarkness.allCases {
            XCTAssertEqual(level.id, level.rawValue)
            XCTAssertFalse(level.displayName.isEmpty)
        }
    }

    func testDitheringAlgorithmHasFiveCases() {
        XCTAssertEqual(
            DitheringAlgorithm.allCases,
            [.atkinson, .floydSteinberg, .bayer4x4, .sierraLite, .threshold]
        )
        for algorithm in DitheringAlgorithm.allCases {
            XCTAssertFalse(algorithm.displayName.isEmpty)
        }
    }

    func testBuildCopiesAndClamping() {
        let single = Array(ESCPOSBuilder.build(paperWidth: .mm58) { b in
            b.initialize()
            b.horizontalRule(character: "-")
            b.cut(mode: .partial)
        })
        XCTAssertTrue(single.count > 35)

        let threeCopies = Array(ESCPOSBuilder.buildCopies(copies: 3, paperWidth: .mm58) { b in
            b.initialize()
            b.horizontalRule(character: "-")
            b.cut(mode: .partial)
        })
        XCTAssertEqual(threeCopies, single + single + single)

        let clampedZero = Array(ESCPOSBuilder.buildCopies(copies: 0, paperWidth: .mm58) { b in
            b.initialize()
            b.horizontalRule(character: "-")
            b.cut(mode: .partial)
        })
        XCTAssertEqual(clampedZero, single)

        let clampedNegative = Array(ESCPOSBuilder.buildCopies(copies: -4, paperWidth: .mm58) { b in
            b.initialize()
            b.horizontalRule(character: "-")
            b.cut(mode: .partial)
        })
        XCTAssertEqual(clampedNegative, single)

        let clampedHigh = Array(ESCPOSBuilder.buildCopies(copies: 15, paperWidth: .mm58) { b in
            b.initialize()
            b.horizontalRule(character: "-")
            b.cut(mode: .partial)
        })
        XCTAssertEqual(clampedHigh.count, single.count * 10)
        XCTAssertEqual(clampedHigh, Array(repeating: single, count: 10).flatMap { $0 })
    }
}
