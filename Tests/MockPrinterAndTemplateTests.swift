import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(Int, Int)] = []

    func append(sent: Int, total: Int) {
        lock.lock()
        entries.append((sent, total))
        lock.unlock()
    }

    func snapshot() -> [(Int, Int)] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }
}

final class MockPrinterAndTemplateTests: XCTestCase {

    private let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeSettings(
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial
    ) -> PrinterSettings {
        var settings = PrinterSettings.default
        settings.paperWidth = paperWidth
        settings.autoCut = autoCut
        settings.cutMode = cutMode
        return settings
    }

    private func assertContainsSequence(_ haystack: [UInt8], _ needle: [UInt8], file: StaticString = #filePath, line: UInt = #line) {
        guard !needle.isEmpty else { return }
        guard haystack.count >= needle.count else {
            XCTFail("Buffer too short to contain \(needle)", file: file, line: line)
            return
        }
        for i in 0...(haystack.count - needle.count) {
            if Array(haystack[i..<(i + needle.count)]) == needle {
                return
            }
        }
        XCTFail("Sequence \(needle) not found in buffer of length \(haystack.count)", file: file, line: line)
    }

    func testMockPrinterTransportLifecycleAndProgress() async throws {
        let transport = MockPrinterTransport(simulatedBadge: .online, chunkDelayNanoseconds: 0)

        let initiallyConnected = await transport.isConnected
        XCTAssertFalse(initiallyConnected)

        do {
            try await transport.send(Data([0x1B, 0x40]), onProgress: nil)
            XCTFail("Expected send while disconnected to throw")
        } catch let error as PrinterTransportError {
            XCTAssertEqual(error, .notConnected)
        }

        try await transport.connect()
        let connected = await transport.isConnected
        XCTAssertTrue(connected)

        let payload = Data(repeating: 0x41, count: 4500)
        let recorder = ProgressRecorder()
        try await transport.send(payload) { sent, total in
            recorder.append(sent: sent, total: total)
        }

        let events = recorder.snapshot()
        XCTAssertFalse(events.isEmpty)
        for index in 1..<events.count {
            XCTAssertGreaterThan(events[index].0, events[index - 1].0)
            XCTAssertEqual(events[index].1, payload.count)
        }
        XCTAssertEqual(events.last?.0, payload.count)
        XCTAssertEqual(events.last?.1, payload.count)

        let jobs = await transport.sentJobs
        XCTAssertEqual(jobs.count, 1)
        XCTAssertEqual(jobs[0].data, payload)
        XCTAssertEqual(jobs[0].byteCount, payload.count)

        for badge in PrinterHealthBadge.allCases {
            await transport.setSimulatedBadge(badge)
            let currentBadge = await transport.simulatedBadge
            XCTAssertEqual(currentBadge, badge)
            let status = try await transport.queryStatus()
            XCTAssertEqual(status.badge, badge)
        }

        await transport.clearHistory()
        let clearedJobs = await transport.sentJobs
        XCTAssertTrue(clearedJobs.isEmpty)

        await transport.disconnect()
        let afterDisconnect = await transport.isConnected
        XCTAssertFalse(afterDisconnect)
    }

    func testAllBuiltInTemplatesRespectAutoCutAndPaperWidth() {
        XCTAssertEqual(BuiltInTemplateKind.allCases.count, 10)
        for kind in BuiltInTemplateKind.allCases {
            let document = ReceiptTemplateDocument.preset(kind)
            XCTAssertEqual(document.kind, kind)
            XCTAssertFalse(kind.category.isEmpty)
            XCTAssertFalse(kind.title.isEmpty)
            XCTAssertFalse(kind.subtitle.isEmpty)
            XCTAssertFalse(kind.icon.isEmpty)

            for width in PaperWidth.allCases {
                let cutBytes = Array(ReceiptTemplateEngine.buildESCPOS(
                    document: document,
                    settings: makeSettings(paperWidth: width, autoCut: true, cutMode: .partial),
                    now: fixedDate
                ))
                XCTAssertEqual(Array(cutBytes.prefix(2)), [0x1B, 0x40], "\(kind) \(width) missing ESC @")
                XCTAssertEqual(Array(cutBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00], "\(kind) \(width) missing partial cut")

                let fullCutBytes = Array(ReceiptTemplateEngine.buildESCPOS(
                    document: document,
                    settings: makeSettings(paperWidth: width, autoCut: true, cutMode: .full),
                    now: fixedDate
                ))
                XCTAssertEqual(Array(fullCutBytes.suffix(4)), [0x1D, 0x56, 0x41, 0x00], "\(kind) \(width) missing full cut")

                let noCutBytes = Array(ReceiptTemplateEngine.buildESCPOS(
                    document: document,
                    settings: makeSettings(paperWidth: width, autoCut: false),
                    now: fixedDate
                ))
                XCTAssertEqual(Array(noCutBytes.prefix(2)), [0x1B, 0x40])
                XCTAssertNotEqual(Array(noCutBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
                XCTAssertNotEqual(Array(noCutBytes.suffix(4)), [0x1D, 0x56, 0x41, 0x00])
            }
        }
    }

    func testWiFiGuestCardIncludesQRCommand() {
        var doc = ReceiptTemplateDocument.preset(.wifiGuestCard)
        doc.includeQRCode = true
        let bytes = Array(ReceiptTemplateEngine.buildESCPOS(
            document: doc,
            settings: makeSettings(paperWidth: .mm80, autoCut: true),
            now: fixedDate
        ))
        // GS ( k fn 181 print symbol
        assertContainsSequence(bytes, [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30])
    }

    func testQuickNoteBuilderFor80mmAnd58mm() {
        for width in PaperWidth.allCases {
            let withTimestamp = Array(ReceiptTemplateEngine.buildQuickNoteESCPOS(
                title: "Desk Note",
                body: "# Tasks\n- [ ] Order thermal rolls\n- [x] Test cutter",
                includeTimestamp: true,
                settings: makeSettings(paperWidth: width, autoCut: true),
                now: fixedDate
            ))
            XCTAssertEqual(Array(withTimestamp.prefix(2)), [0x1B, 0x40])
            XCTAssertEqual(Array(withTimestamp.suffix(4)), [0x1D, 0x56, 0x42, 0x00])

            let withoutTimestamp = Array(ReceiptTemplateEngine.buildQuickNoteESCPOS(
                title: "Short",
                body: "Just a note.",
                includeTimestamp: false,
                settings: makeSettings(paperWidth: width, autoCut: false),
                now: fixedDate
            ))
            XCTAssertEqual(Array(withoutTimestamp.prefix(2)), [0x1B, 0x40])
            XCTAssertNotEqual(Array(withoutTimestamp.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
            XCTAssertNotEqual(Array(withoutTimestamp.suffix(4)), [0x1D, 0x56, 0x41, 0x00])
        }
    }

    func testQRLabelBuilderFor80mmAnd58mm() throws {
        for width in PaperWidth.allCases {
            let bytes = Array(try ReceiptTemplateEngine.buildQRLabelESCPOS(
                headline: "Bin A-12",
                subtitle: "Thermal Rolls",
                qrPayload: "https://example.com/bin/A-12",
                barcodePayload: "BIN-A12",
                barcodeSymbology: .code128,
                footer: "Handle with care",
                settings: makeSettings(paperWidth: width, autoCut: true)
            ))
            XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40])
            assertContainsSequence(bytes, [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30])
            assertContainsSequence(bytes, [0x1D, 0x6B, 73])
            assertContainsSequence(bytes, [0x7B, 0x42])
            XCTAssertEqual(Array(bytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
        }

        XCTAssertThrowsError(try ReceiptTemplateEngine.buildQRLabelESCPOS(
            headline: "Bad",
            subtitle: "",
            qrPayload: nil,
            barcodePayload: "123",
            barcodeSymbology: .ean13,
            footer: "",
            settings: makeSettings()
        ))
    }

    func testPhotoBuilderFor80mmAnd58mm() {
        for width in PaperWidth.allCases {
            let img = GrayscaleImage(
                width: width.dotWidth,
                height: 16,
                pixels: Array(repeating: 128, count: width.dotWidth * 16)
            )
            let bitmap = DitheringEngine.dither(img, algorithm: .atkinson)

            let bytes = Array(ReceiptTemplateEngine.buildPhotoESCPOS(
                bitmap: bitmap,
                caption: "Receipt Snapshot",
                showBorderFrame: true,
                settings: makeSettings(paperWidth: width, autoCut: true)
            ))
            XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40])
            assertContainsSequence(bytes, [0x1D, 0x76, 0x30, 0x00])
            XCTAssertEqual(Array(bytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
        }
    }

    func testTestPageBuilderFor80mmAnd58mm() {
        for width in PaperWidth.allCases {
            let bytes = Array(ReceiptTemplateEngine.buildTestPageESCPOS(
                printerName: "Studio TM-m30",
                endpointSummary: "192.168.1.50:9100",
                settings: makeSettings(paperWidth: width, autoCut: true),
                now: fixedDate
            ))
            XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40])
            assertContainsSequence(bytes, Array("Studio TM-m30".utf8))
            assertContainsSequence(bytes, Array("192.168.1.50:9100".utf8))
            XCTAssertEqual(Array(bytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
        }
    }

    func testPrinterSettingsBackwardsCompatibleDecoding() throws {
        let legacyJSON = Data(#"""
        {
            "paperWidth": "mm58",
            "autoCut": false,
            "cutMode": "full",
            "extraFeedLinesBeforeCut": 2,
            "defaultDithering": "floydSteinberg",
            "cashDrawerEnabled": true,
            "cashDrawerPin": 1,
            "useSimulatorMock": true,
            "codePage": 19,
            "printDensityHint": 85
        }
        """#.utf8)
        let decoded = try JSONDecoder().decode(PrinterSettings.self, from: legacyJSON)
        XCTAssertEqual(decoded.paperWidth, .mm58)
        XCTAssertFalse(decoded.autoCut)
        XCTAssertEqual(decoded.cutMode, .full)
        XCTAssertEqual(decoded.extraFeedLinesBeforeCut, 2)
        XCTAssertEqual(decoded.defaultDithering, .floydSteinberg)
        XCTAssertTrue(decoded.cashDrawerEnabled)
        XCTAssertEqual(decoded.cashDrawerPin, .pin5)
        XCTAssertTrue(decoded.useSimulatorMock)
        XCTAssertEqual(decoded.codePage, .cp858)
        XCTAssertEqual(decoded.printDensityHint, 85)
        XCTAssertEqual(decoded.printDarkness, .normal)

        var updated = decoded
        updated.printDarkness = .extraCrisp
        let roundTripped = try JSONDecoder().decode(PrinterSettings.self, from: JSONEncoder().encode(updated))
        XCTAssertEqual(roundTripped.printDarkness, .extraCrisp)
    }

    func testBuildDrawingESCPOSFor80mmAnd58mm() {
        for width in PaperWidth.allCases {
            let img = GrayscaleImage(
                width: width.dotWidth,
                height: 24,
                pixels: Array(repeating: 64, count: width.dotWidth * 24)
            )
            let bitmap = DitheringEngine.dither(img, algorithm: .atkinson)

            let cutBytes = Array(ReceiptTemplateEngine.buildDrawingESCPOS(
                bitmap: bitmap,
                title: "Desk Sketch",
                settings: makeSettings(paperWidth: width, autoCut: true)
            ))
            XCTAssertEqual(Array(cutBytes.prefix(2)), [0x1B, 0x40])
            assertContainsSequence(cutBytes, Array("Desk Sketch".utf8))
            assertContainsSequence(cutBytes, [0x1D, 0x76, 0x30, 0x00])
            XCTAssertEqual(Array(cutBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])

            let noCutBytes = Array(ReceiptTemplateEngine.buildDrawingESCPOS(
                bitmap: bitmap,
                title: "Desk Sketch",
                settings: makeSettings(paperWidth: width, autoCut: false)
            ))
            XCTAssertNotEqual(Array(noCutBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
            XCTAssertNotEqual(Array(noCutBytes.suffix(4)), [0x1D, 0x56, 0x41, 0x00])
        }
    }

    func testBuildPhotoboothESCPOSFor80mmAnd58mm() {
        for width in PaperWidth.allCases {
            let img = GrayscaleImage(
                width: width.dotWidth,
                height: 32,
                pixels: Array(repeating: 120, count: width.dotWidth * 32)
            )
            let bitmap = DitheringEngine.dither(img, algorithm: .sierraLite)

            let cutBytes = Array(ReceiptTemplateEngine.buildPhotoboothESCPOS(
                bitmap: bitmap,
                settings: makeSettings(paperWidth: width, autoCut: true)
            ))
            XCTAssertEqual(Array(cutBytes.prefix(2)), [0x1B, 0x40])
            assertContainsSequence(cutBytes, [0x1D, 0x76, 0x30, 0x00])
            XCTAssertEqual(Array(cutBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])

            let noCutBytes = Array(ReceiptTemplateEngine.buildPhotoboothESCPOS(
                bitmap: bitmap,
                settings: makeSettings(paperWidth: width, autoCut: false)
            ))
            XCTAssertNotEqual(Array(noCutBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
            XCTAssertNotEqual(Array(noCutBytes.suffix(4)), [0x1D, 0x56, 0x41, 0x00])
        }
    }
}
