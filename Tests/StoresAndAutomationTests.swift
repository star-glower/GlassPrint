import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class StoresAndAutomationTests: XCTestCase {

    private func makeTempDirectory(prefix: String = "GlassPrintTests") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func assertContainsSequence(
        _ haystack: [UInt8],
        _ needle: [UInt8],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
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

    // MARK: - CustomPresetStore

    func testCustomPresetStoreCRUDAndPinnedSorting() throws {
        let dir = try makeTempDirectory(prefix: "PresetCRUD")
        defer { try? FileManager.default.removeItem(at: dir) }

        XCTAssertTrue(CustomPresetStore.load(from: dir).isEmpty)

        let t1 = Date(timeIntervalSince1970: 1_700_000_100)
        let t2 = Date(timeIntervalSince1970: 1_700_000_200)
        let t3 = Date(timeIntervalSince1970: 1_700_000_300)

        let oldest = SavedPrintPreset(
            name: "Oldest Note",
            isPinned: false,
            createdAt: t1,
            updatedAt: t1,
            payload: .quickNote(QuickNotePresetData(title: "Old", body: "Body 1", includeTimestamp: false))
        )
        let middle = SavedPrintPreset(
            name: "Middle Banner",
            isPinned: false,
            createdAt: t2,
            updatedAt: t2,
            payload: .banner(BannerDocument(text: "OPEN", subtitle: "Come in"))
        )
        let newest = SavedPrintPreset(
            name: "Newest QR",
            isPinned: false,
            createdAt: t3,
            updatedAt: t3,
            payload: .qrLabel(QRLabelPresetData(headline: "Wi-Fi", wifiSSID: "Guest"))
        )

        CustomPresetStore.upsert(oldest, in: dir)
        CustomPresetStore.upsert(middle, in: dir)
        CustomPresetStore.upsert(newest, in: dir)

        let ordered = CustomPresetStore.load(from: dir)
        XCTAssertEqual(ordered.map(\.id), [newest.id, middle.id, oldest.id])

        // Pin oldest -> jumps to front despite older timestamp.
        let pinned = CustomPresetStore.togglePinned(id: oldest.id, in: dir)
        XCTAssertEqual(pinned.first?.id, oldest.id)
        XCTAssertEqual(pinned.first?.isPinned, true)

        // Rename trims whitespace and ignores blank names.
        let renamed = CustomPresetStore.rename(id: oldest.id, to: "  Daily Focus  ", in: dir)
        XCTAssertEqual(renamed.first(where: { $0.id == oldest.id })?.name, "Daily Focus")
        let ignoredRename = CustomPresetStore.rename(id: oldest.id, to: "   \n  ", in: dir)
        XCTAssertEqual(ignoredRename.first(where: { $0.id == oldest.id })?.name, "Daily Focus")

        // Duplicate gets a fresh UUID, unpinned state, and copied payload.
        let afterDuplicate = CustomPresetStore.duplicate(id: oldest.id, in: dir)
        XCTAssertEqual(afterDuplicate.count, 4)
        let copy = try XCTUnwrap(afterDuplicate.first(where: { $0.name == "Daily Focus Copy" }))
        XCTAssertNotEqual(copy.id, oldest.id)
        XCTAssertFalse(copy.isPinned)
        XCTAssertEqual(copy.payload, oldest.payload)

        // Delete removes target; deleting unknown ID is a safe no-op.
        let afterDelete = CustomPresetStore.delete(id: copy.id, in: dir)
        XCTAssertEqual(afterDelete.count, 3)
        XCTAssertNil(afterDelete.first(where: { $0.id == copy.id }))
        let afterNoOp = CustomPresetStore.delete(id: UUID(), in: dir)
        XCTAssertEqual(afterNoOp.count, 3)
    }

    func testCustomPresetStoreJSONExportImportAndUUIDDeduplication() throws {
        let sourceDir = try makeTempDirectory(prefix: "PresetExport")
        let freshDir = try makeTempDirectory(prefix: "PresetImportFresh")
        defer {
            try? FileManager.default.removeItem(at: sourceDir)
            try? FileManager.default.removeItem(at: freshDir)
        }

        let sharedID = UUID()
        let fixedDate = Date(timeIntervalSince1970: 1_750_000_000)
        let original = SavedPrintPreset(
            id: sharedID,
            name: "Shared Slip",
            isPinned: true,
            createdAt: fixedDate,
            updatedAt: fixedDate,
            payload: .quickNote(QuickNotePresetData(title: "Team", body: "Standup at 10", includeTimestamp: true))
        )
        CustomPresetStore.save([original], to: sourceDir)

        let exported = try CustomPresetStore.exportJSONData(CustomPresetStore.load(from: sourceDir))
        XCTAssertFalse(exported.isEmpty)

        // Fresh import preserves exact UUID and payload.
        let importedFresh = try CustomPresetStore.importJSONData(exported, mergingInto: freshDir)
        XCTAssertEqual(importedFresh.count, 1)
        XCTAssertEqual(importedFresh[0].id, sharedID)
        XCTAssertEqual(importedFresh[0].payload, original.payload)
        XCTAssertTrue(importedFresh[0].isPinned)

        // Merging into sourceDir deduplicates the colliding UUID cleanly.
        let merged = try CustomPresetStore.importJSONData(exported, mergingInto: sourceDir)
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(Set(merged.map(\.id)).count, 2)
        XCTAssertTrue(merged.contains(where: { $0.id == sharedID }))
        let reassigned = try XCTUnwrap(merged.first(where: { $0.id != sharedID }))
        XCTAssertEqual(reassigned.name, original.name)
        XCTAssertEqual(reassigned.payload, original.payload)
    }

    // MARK: - PrintCartStore

    func testPrintCartStoreCRUDCopiesClampingMoveAndClear() throws {
        let dir = try makeTempDirectory(prefix: "CartCRUD")
        defer { try? FileManager.default.removeItem(at: dir) }

        XCTAssertTrue(PrintCartStore.load(from: dir).isEmpty)

        let itemA = PrintCartItem(
            title: "Note A",
            modeLabel: "Note",
            iconName: "note.text",
            previewSnippet: "First",
            paperWidth: .mm80,
            copies: -2,
            payloadFileName: "job-a.bin"
        )
        let itemB = PrintCartItem(
            title: "QR B",
            modeLabel: "QR",
            iconName: "qrcode",
            previewSnippet: "Second",
            paperWidth: .mm58,
            copies: 15,
            payloadFileName: "job-b.bin"
        )
        let itemC = PrintCartItem(
            title: "Banner C",
            modeLabel: "Banner",
            iconName: "textformat.size.larger",
            previewSnippet: "Third",
            paperWidth: .mm80,
            copies: 2,
            payloadFileName: "job-c.bin"
        )
        XCTAssertEqual(itemA.copies, 1)
        XCTAssertEqual(itemB.copies, 10)

        let payloadA = Data([0x1B, 0x40, 0x41])
        let payloadB = Data([0x1B, 0x40, 0x42])
        let payloadC = Data([0x1B, 0x40, 0x43])

        PrintCartStore.enqueue(item: itemA, payload: payloadA, in: dir)
        PrintCartStore.enqueue(item: itemB, payload: payloadB, in: dir)
        PrintCartStore.enqueue(item: itemC, payload: payloadC, in: dir)

        let loaded = PrintCartStore.load(from: dir)
        XCTAssertEqual(loaded.map(\.id), [itemA.id, itemB.id, itemC.id])
        XCTAssertEqual(PrintCartStore.loadPayload(for: itemA, in: dir), payloadA)
        XCTAssertEqual(PrintCartStore.loadPayload(for: itemB, in: dir), payloadB)
        XCTAssertEqual(PrintCartStore.loadPayload(for: itemC, in: dir), payloadC)

        // Copies clamping via updateCopies.
        let clampedLow = PrintCartStore.updateCopies(id: itemA.id, copies: 0, in: dir)
        XCTAssertEqual(clampedLow.first(where: { $0.id == itemA.id })?.copies, 1)
        let clampedHigh = PrintCartStore.updateCopies(id: itemA.id, copies: 99, in: dir)
        XCTAssertEqual(clampedHigh.first(where: { $0.id == itemA.id })?.copies, 10)

        // Move index 2 -> 0 yields [C, A, B].
        let movedFront = PrintCartStore.move(fromOffsets: IndexSet(integer: 2), toOffset: 0, in: dir)
        XCTAssertEqual(movedFront.map(\.id), [itemC.id, itemA.id, itemB.id])

        // Move index 0 -> 3 yields [A, B, C].
        let movedBack = PrintCartStore.move(fromOffsets: IndexSet(integer: 0), toOffset: 3, in: dir)
        XCTAssertEqual(movedBack.map(\.id), [itemA.id, itemB.id, itemC.id])

        // Removing an item deletes its unreferenced payload file.
        let afterRemove = PrintCartStore.remove(id: itemB.id, in: dir)
        XCTAssertEqual(afterRemove.map(\.id), [itemA.id, itemC.id])
        XCTAssertNil(PrintCartStore.loadPayload(for: itemB, in: dir))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("job-b.bin").path))

        // Shared payload file is retained until the last referencing item is removed.
        let itemADup = PrintCartItem(
            title: "Note A Clone",
            modeLabel: "Note",
            iconName: "note.text",
            previewSnippet: "Shared",
            paperWidth: .mm80,
            copies: 1,
            payloadFileName: "job-a.bin"
        )
        PrintCartStore.enqueue(item: itemADup, payload: payloadA, in: dir)
        PrintCartStore.remove(id: itemA.id, in: dir)
        XCTAssertEqual(PrintCartStore.loadPayload(for: itemADup, in: dir), payloadA)
        PrintCartStore.remove(id: itemADup.id, in: dir)
        XCTAssertNil(PrintCartStore.loadPayload(for: itemADup, in: dir))

        PrintCartStore.clear(in: dir)
        XCTAssertTrue(PrintCartStore.load(from: dir).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))
    }

    func testPrintCartStorePathTraversalSafety() throws {
        let parent = try makeTempDirectory(prefix: "CartParent")
        let cartDir = parent.appendingPathComponent("cart", isDirectory: true)
        try FileManager.default.createDirectory(at: cartDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }

        let secretURL = parent.appendingPathComponent("secret.bin")
        try Data("TOPSECRET".utf8).write(to: secretURL)

        let badNames = ["../secret.bin", "sub/job.bin", "sub\\job.bin", ".", "..", ""]
        for badName in badNames {
            let item = PrintCartItem(
                title: "Bad",
                modeLabel: "Note",
                iconName: "note.text",
                previewSnippet: "",
                paperWidth: .mm80,
                copies: 1,
                payloadFileName: badName
            )
            let result = PrintCartStore.enqueue(item: item, payload: Data([0xAA]), in: cartDir)
            XCTAssertTrue(result.isEmpty, "Expected traversal filename '\(badName)' to be rejected")
            XCTAssertNil(PrintCartStore.loadPayload(for: item, in: cartDir))
        }

        // Verify sibling secret file was not overwritten.
        XCTAssertEqual(try Data(contentsOf: secretURL), Data("TOPSECRET".utf8))
    }

    func testPrintCartContinuousSeparatorESCPOS() {
        for width in PaperWidth.allCases {
            let bytes = Array(PrintCartStore.buildContinuousSeparatorESCPOS(paperWidth: width))
            let expectedRule = Array(String(repeating: ".", count: width.charactersPerLineFontA).utf8) + [0x0A]
            assertContainsSequence(bytes, expectedRule)
            XCTAssertEqual(Array(bytes.suffix(3)), [0x1B, 0x64, 0x02])
            // Continuous separator must never emit GS V cut.
            for index in 0..<(bytes.count - 1) {
                XCTAssertFalse(bytes[index] == 0x1D && bytes[index + 1] == 0x56)
            }
        }
    }

    // MARK: - GlassPrintDeepLink

    func testGlassPrintDeepLinkRoutesAndQueryFlags() throws {
        XCTAssertEqual(GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://share"))), .share)
        XCTAssertEqual(GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://setup"))), .setup)
        XCTAssertEqual(GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://feed"))), .feed(cutMode: nil))
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://feed?cutMode=partial"))),
            .feed(cutMode: .partial)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://feed?cut=full"))),
            .feed(cutMode: .full)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://note?title=Hello%20World&text=Buy%20milk%20%26%20eggs&timestamp=0&autoprint=1&queue=true"))),
            .note(title: "Hello World", text: "Buy milk & eggs", includeTimestamp: false, autoPrint: true, enqueue: true)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://note?text=Quick&timestamp=1&autoprint=yes"))),
            .note(title: nil, text: "Quick", includeTimestamp: true, autoPrint: true, enqueue: false)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://qr?headline=WiFi&data=https%3A%2F%2Fexample.com%2Fa%3Fb%3D1&footer=Scan&autoprint=true&queue=1"))),
            .qr(headline: "WiFi", data: "https://example.com/a?b=1", footer: "Scan", autoPrint: true, enqueue: true)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://banner?text=OPEN%20NOW&subtitle=Welcome&autoprint=0"))),
            .banner(text: "OPEN NOW", subtitle: "Welcome", autoPrint: false, enqueue: false)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://fortune?autoprint=yes&queue=0"))),
            .fortune(autoPrint: true, enqueue: false)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint://puzzle?kind=battleship&queue=yes"))),
            .puzzle(kindRawValue: "battleship", autoPrint: false, enqueue: true)
        )
        XCTAssertEqual(
            GlassPrintDeepLink.parse(try XCTUnwrap(URL(string: "glassprint:///fortune?autoprint=1"))),
            .fortune(autoPrint: true, enqueue: false)
        )

        // Invalid or incomplete URLs must return nil.
        let invalidLinks = [
            "https://note?text=hi",
            "glassprint://",
            "glassprint://unknown",
            "glassprint://note",
            "glassprint://note?text=%20%20",
            "glassprint://qr",
            "glassprint://banner",
        ]
        for raw in invalidLinks {
            let url = try XCTUnwrap(URL(string: raw))
            XCTAssertNil(GlassPrintDeepLink.parse(url), "Expected nil for invalid link: \(raw)")
        }
    }

    // MARK: - ClipboardDetector

    func testClipboardDetectorClassifiesAllKindsAndRoundtripsWiFi() {
        XCTAssertEqual(
            ClipboardDetector.classify("  https://example.com/path?x=1  "),
            .url("https://example.com/path?x=1")
        )
        XCTAssertEqual(
            ClipboardDetector.classify("http://192.168.1.50:8080/status"),
            .url("http://192.168.1.50:8080/status")
        )

        let ssid = "Cafe\\Guest;Net,\"1\":"
        let password = "p:a\\s;s,\"w\""
        let encodedWiFi = QRAndBarcodeBuilder.wifiPayload(
            ssid: ssid,
            password: password,
            security: .wpa,
            isHidden: true
        )
        XCTAssertEqual(
            ClipboardDetector.classify(encodedWiFi),
            .wifi(ssid: ssid, password: password, security: "WPA", hidden: true)
        )

        let openWiFi = QRAndBarcodeBuilder.wifiPayload(
            ssid: "Lobby",
            password: "",
            security: .none,
            isHidden: false
        )
        XCTAssertEqual(
            ClipboardDetector.classify(openWiFi),
            .wifi(ssid: "Lobby", password: "", security: "nopass", hidden: false)
        )

        XCTAssertEqual(
            ClipboardDetector.classify("Line 1\r\nLine 2\rLine 3"),
            .multilineNote("Line 1\nLine 2\nLine 3")
        )
        XCTAssertEqual(
            ClipboardDetector.classify("  Hello receipt!  "),
            .shortText("Hello receipt!")
        )
        XCTAssertNil(ClipboardDetector.classify(nil))
        XCTAssertNil(ClipboardDetector.classify(""))
        XCTAssertNil(ClipboardDetector.classify("   \n\t  "))
    }

    // MARK: - PrinterSettings & Localized Status Badges

    func testPrinterSettingsLegacyDecodeDefaultsAllowAutoPrintFromLinksToFalse() throws {
        let legacyJSON = Data(#"""
        {
            "paperWidth": "mm80",
            "autoCut": true,
            "cutMode": "partial",
            "extraFeedLinesBeforeCut": 4,
            "defaultDithering": "atkinson",
            "cashDrawerEnabled": false,
            "cashDrawerPin": 0,
            "useSimulatorMock": false,
            "codePage": 0,
            "printDensityHint": 100
        }
        """#.utf8)
        let decoded = try JSONDecoder().decode(PrinterSettings.self, from: legacyJSON)
        XCTAssertEqual(decoded.printDarkness, .normal)
        XCTAssertEqual(decoded.appLanguage, .english)
        XCTAssertFalse(decoded.allowAutoPrintFromLinks)

        var updated = decoded
        updated.allowAutoPrintFromLinks = true
        let roundTripped = try JSONDecoder().decode(PrinterSettings.self, from: JSONEncoder().encode(updated))
        XCTAssertTrue(roundTripped.allowAutoPrintFromLinks)
    }

    func testPrinterHealthBadgeLocalizedDisplayTitles() {
        XCTAssertEqual(PrinterHealthBadge.error.displayTitle(for: .english), "Printer Error")
        XCTAssertEqual(PrinterHealthBadge.error.displayTitle(for: .german), "Druckerfehler")
        XCTAssertEqual(PrinterHealthBadge.error.displayTitle(for: .russian), "Ошибка")

        for badge in PrinterHealthBadge.allCases {
            XCTAssertEqual(badge.displayTitle, badge.displayTitle(for: .english))
            for language in AppLanguage.allCases {
                XCTAssertFalse(badge.displayTitle(for: language).isEmpty)
            }
        }
    }
}
