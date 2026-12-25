import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class LabelEngineTests: XCTestCase {

    private let qrPrintSequence: [UInt8] = [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]
    private let doubleSizeSequence: [UInt8] = [0x1D, 0x21, 0x11]
    private let normalSizeSequence: [UInt8] = [0x1D, 0x21, 0x00]
    private let inverseOnSequence: [UInt8] = [0x1D, 0x42, 0x01]
    private let inverseOffSequence: [UInt8] = [0x1D, 0x42, 0x00]
    private let partialCutSequence: [UInt8] = [0x1D, 0x56, 0x42, 0x00]
    private let fullCutSequence: [UInt8] = [0x1D, 0x56, 0x41, 0x00]

    private func makeUTCDate(year: Int, month: Int, day: Int, hour: Int = 12) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return calendar.date(from: components)!
    }

    private func makeSettings(
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial,
        extraFeedLinesBeforeCut: UInt8 = 3,
        codePage: ESCPOSCodePage = .utf8,
        appLanguage: AppLanguage = .english
    ) -> PrinterSettings {
        var settings = PrinterSettings.default
        settings.paperWidth = paperWidth
        settings.autoCut = autoCut
        settings.cutMode = cutMode
        settings.extraFeedLinesBeforeCut = extraFeedLinesBeforeCut
        settings.codePage = codePage
        settings.appLanguage = appLanguage
        return settings
    }

    private func containsSequence(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else {
            return false
        }
        for i in 0...(haystack.count - needle.count) {
            if Array(haystack[i..<(i + needle.count)]) == needle {
                return true
            }
        }
        return false
    }

    private func countOccurrences(_ haystack: [UInt8], of needle: [UInt8]) -> Int {
        guard !needle.isEmpty, haystack.count >= needle.count else {
            return 0
        }
        var count = 0
        var i = 0
        while i <= haystack.count - needle.count {
            if Array(haystack[i..<(i + needle.count)]) == needle {
                count += 1
                i += needle.count
            } else {
                i += 1
            }
        }
        return count
    }

    private func containsUTF8(_ bytes: [UInt8], _ text: String) -> Bool {
        containsSequence(bytes, Array(text.utf8))
    }

    // MARK: - Metadata & Localization

    func testLabelKindsAndStorageConditionsMetadataAcrossLanguages() {
        XCTAssertEqual(ThermalLabelKind.allCases, [.storageBox, .fridgeExpiry, .nameBadge, .tearOffTicket])
        XCTAssertEqual(Set(ThermalLabelKind.allCases.map(\.id)).count, 4)

        for kind in ThermalLabelKind.allCases {
            XCTAssertFalse(kind.systemImage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            let en = kind.displayName(for: .english)
            let de = kind.displayName(for: .german)
            let ru = kind.displayName(for: .russian)
            XCTAssertFalse(en.isEmpty)
            XCTAssertFalse(de.isEmpty)
            XCTAssertFalse(ru.isEmpty)
            XCTAssertEqual(kind.displayName, en)
            XCTAssertNotEqual(en, de)
            XCTAssertNotEqual(en, ru)
        }

        XCTAssertEqual(StorageCondition.allCases, [.fridge, .freezer, .pantry])
        for condition in StorageCondition.allCases {
            XCTAssertFalse(condition.displayName(for: .english).isEmpty)
            XCTAssertFalse(condition.displayName(for: .german).isEmpty)
            XCTAssertFalse(condition.displayName(for: .russian).isEmpty)
        }
    }

    // MARK: - Storage Box

    func testStorageBoxQRAndHandlingBanners() {
        let baseDate = makeUTCDate(year: 2026, month: 6, day: 15)
        let fullDoc = ThermalLabelDocument(
            kind: .storageBox,
            boxCode: "ATTIC-42",
            boxCategory: "Winter Gear",
            boxItems: "Coats\nBoots\nScarves",
            isFragile: true,
            isThisSideUp: true,
            boxIncludeQR: true,
            prepDate: baseDate
        )

        let fullPreview = ThermalLabelEngine.previewLines(for: fullDoc, paperWidth: .mm80, language: .english)
        let fullJoined = fullPreview.joined(separator: "\n")
        XCTAssertTrue(fullJoined.contains("ATTIC-42"))
        XCTAssertTrue(fullJoined.contains("*** FRAGILE ***"))
        XCTAssertTrue(fullJoined.contains("^^^ THIS SIDE UP ^^^"))
        XCTAssertTrue(fullJoined.contains("[QR: ATTIC-42]"))

        let fullBytes = Array(ThermalLabelEngine.buildESCPOS(
            document: fullDoc,
            settings: makeSettings(paperWidth: .mm80, appLanguage: .english)
        ))
        XCTAssertEqual(Array(fullBytes.prefix(2)), [0x1B, 0x40])
        XCTAssertTrue(containsSequence(fullBytes, doubleSizeSequence))
        XCTAssertTrue(containsSequence(fullBytes, normalSizeSequence))
        XCTAssertTrue(containsSequence(fullBytes, inverseOnSequence))
        XCTAssertTrue(containsSequence(fullBytes, inverseOffSequence))
        XCTAssertTrue(containsSequence(fullBytes, qrPrintSequence))
        XCTAssertTrue(containsUTF8(fullBytes, "ATTIC-42"))
        XCTAssertTrue(containsUTF8(fullBytes, "*** FRAGILE ***"))
        XCTAssertTrue(containsUTF8(fullBytes, "^^^ THIS SIDE UP ^^^"))

        var bareDoc = fullDoc
        bareDoc.isFragile = false
        bareDoc.isThisSideUp = false
        bareDoc.boxIncludeQR = false

        let barePreview = ThermalLabelEngine.previewLines(for: bareDoc, paperWidth: .mm80, language: .english).joined(separator: "\n")
        XCTAssertFalse(barePreview.contains("FRAGILE"))
        XCTAssertFalse(barePreview.contains("THIS SIDE UP"))
        XCTAssertFalse(barePreview.contains("[QR:"))

        let bareBytes = Array(ThermalLabelEngine.buildESCPOS(
            document: bareDoc,
            settings: makeSettings(paperWidth: .mm80, appLanguage: .english)
        ))
        XCTAssertFalse(containsSequence(bareBytes, qrPrintSequence))
        XCTAssertFalse(containsSequence(bareBytes, inverseOnSequence))
        XCTAssertFalse(containsUTF8(bareBytes, "FRAGILE"))
        XCTAssertFalse(containsUTF8(bareBytes, "THIS SIDE UP"))
    }

    // MARK: - Fridge & Expiry

    func testFridgeExpiryBestByDateLeapYearAndClamping() {
        let leapStart = makeUTCDate(year: 2024, month: 2, day: 28)
        let leapDay = ThermalLabelEngine.bestByDate(from: leapStart, shelfLifeDays: 1)
        XCTAssertEqual(ThermalLabelEngine.formatDate(leapDay, language: .english), "2024-02-29")
        XCTAssertEqual(ThermalLabelEngine.formatDate(leapDay, language: .german), "29.02.2024")
        XCTAssertEqual(ThermalLabelEngine.formatDate(leapDay, language: .russian), "29.02.2024")

        let afterLeap = ThermalLabelEngine.bestByDate(from: leapStart, shelfLifeDays: 2)
        XCTAssertEqual(ThermalLabelEngine.formatDate(afterLeap, language: .english), "2024-03-01")

        let nonLeapStart = makeUTCDate(year: 2026, month: 2, day: 28)
        let nonLeapNext = ThermalLabelEngine.bestByDate(from: nonLeapStart, shelfLifeDays: 1)
        XCTAssertEqual(ThermalLabelEngine.formatDate(nonLeapNext, language: .english), "2026-03-01")

        let clampedZero = ThermalLabelEngine.bestByDate(from: leapStart, shelfLifeDays: -14)
        XCTAssertEqual(clampedZero, leapStart)
        XCTAssertEqual(ThermalLabelEngine.formatDate(clampedZero, language: .english), "2024-02-28")

        let negativeDoc = ThermalLabelDocument(kind: .fridgeExpiry, prepDate: leapStart, shelfLifeDays: -5)
        XCTAssertEqual(negativeDoc.shelfLifeDays, 0)
    }

    func testFridgeExpiryAllergensAndLocalizedOutput() {
        let prepDate = makeUTCDate(year: 2024, month: 2, day: 27)
        let doc = ThermalLabelDocument(
            kind: .fridgeExpiry,
            itemName: "Pesto Sauce",
            prepDate: prepDate,
            shelfLifeDays: 2,
            storageCondition: .freezer,
            allergens: "Nuts, Dairy"
        )

        let expectations: [(AppLanguage, String, String, String, String)] = [
            (.english, "EXPIRY LABEL", "2024-02-29", "ALLERGENS: Nuts, Dairy", "FREEZER"),
            (.german, "HALTBARKEITSETIKETT", "29.02.2024", "ALLERGENE: Nuts, Dairy", "TIEFKÜHLFACH"),
            (.russian, "СРОК ХРАНЕНИЯ", "29.02.2024", "АЛЛЕРГЕНЫ: Nuts, Dairy", "МОРОЗИЛЬНИК")
        ]

        for (lang, header, bestBy, allergenText, conditionText) in expectations {
            let preview = ThermalLabelEngine.previewLines(for: doc, paperWidth: .mm80, language: lang).joined(separator: "\n")
            XCTAssertTrue(preview.contains(header), "Missing header for \(lang)")
            XCTAssertTrue(preview.contains(bestBy), "Missing best-by date for \(lang)")
            XCTAssertTrue(preview.contains(allergenText), "Missing allergen line for \(lang)")
            XCTAssertTrue(preview.contains(conditionText), "Missing storage badge for \(lang)")

            let bytes = Array(ThermalLabelEngine.buildESCPOS(
                document: doc,
                settings: makeSettings(paperWidth: .mm80, codePage: .utf8, appLanguage: lang)
            ))
            XCTAssertTrue(containsUTF8(bytes, header))
            XCTAssertTrue(containsUTF8(bytes, bestBy))
            XCTAssertTrue(containsUTF8(bytes, allergenText))
        }

        var noAllergenDoc = doc
        noAllergenDoc.allergens = "   "
        let cleanPreview = ThermalLabelEngine.previewLines(for: noAllergenDoc, paperWidth: .mm80, language: .english).joined(separator: "\n")
        XCTAssertFalse(cleanPreview.contains("ALLERGENS"))

        var ruPlural = doc
        ruPlural.shelfLifeDays = 1
        XCTAssertTrue(ThermalLabelEngine.previewLines(for: ruPlural, paperWidth: .mm80, language: .russian).joined(separator: "\n").contains("1 день"))
        ruPlural.shelfLifeDays = 3
        XCTAssertTrue(ThermalLabelEngine.previewLines(for: ruPlural, paperWidth: .mm80, language: .russian).joined(separator: "\n").contains("3 дня"))
        ruPlural.shelfLifeDays = 11
        XCTAssertTrue(ThermalLabelEngine.previewLines(for: ruPlural, paperWidth: .mm80, language: .russian).joined(separator: "\n").contains("11 дней"))
    }

    // MARK: - Name Badge

    func testNameBadgeDoubleSizeAndQR() {
        let withQR = ThermalLabelDocument(
            kind: .nameBadge,
            badgeFullName: "Maya Lin",
            badgeRole: "Keynote",
            badgeOrg: "Thermal Summit",
            badgeHandle: "@mayalin",
            badgeQRPayload: "https://example.com/maya"
        )

        let bytes = Array(ThermalLabelEngine.buildESCPOS(
            document: withQR,
            settings: makeSettings(paperWidth: .mm80, appLanguage: .english)
        ))
        XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40])
        XCTAssertTrue(containsSequence(bytes, doubleSizeSequence))
        XCTAssertTrue(containsSequence(bytes, normalSizeSequence))
        XCTAssertTrue(containsSequence(bytes, qrPrintSequence))
        XCTAssertTrue(containsUTF8(bytes, "EVENT BADGE"))
        XCTAssertTrue(containsUTF8(bytes, "Maya Lin"))
        XCTAssertTrue(containsUTF8(bytes, "Keynote"))
        XCTAssertTrue(containsUTF8(bytes, "@mayalin"))

        let preview = ThermalLabelEngine.previewLines(for: withQR, paperWidth: .mm80, language: .english).joined(separator: "\n")
        XCTAssertTrue(preview.contains("Maya Lin"))
        XCTAssertTrue(preview.contains("[QR]"))

        var withoutQR = withQR
        withoutQR.badgeQRPayload = "   "
        let noQRBytes = Array(ThermalLabelEngine.buildESCPOS(
            document: withoutQR,
            settings: makeSettings(paperWidth: .mm80, appLanguage: .english)
        ))
        XCTAssertFalse(containsSequence(noQRBytes, qrPrintSequence))
        XCTAssertFalse(ThermalLabelEngine.previewLines(for: withoutQR, paperWidth: .mm80, language: .english).joined(separator: "\n").contains("[QR]"))
    }

    // MARK: - Tear-Off Ticket

    func testTearOffTicketSequentialSerialsScissorDividerAndClamping() {
        let ticketsDoc = ThermalLabelDocument(
            kind: .tearOffTicket,
            ticketEventTitle: "Indie Night",
            ticketDateText: "Sat 19:30",
            ticketVenueOrSeat: "Hall B",
            ticketSerialPrefix: "#",
            ticketSerialStart: 1,
            ticketCount: 5,
            ticketIncludeQR: true
        )

        let expectedSerials = ["#001", "#002", "#003", "#004", "#005"]
        let preview = ThermalLabelEngine.previewLines(for: ticketsDoc, paperWidth: .mm80, language: .english)
        let previewJoined = preview.joined(separator: "\n")

        for serial in expectedSerials {
            XCTAssertTrue(previewJoined.contains(serial), "Preview missing ticket serial \(serial)")
        }
        XCTAssertTrue(preview.contains { $0.contains("8<") }, "Preview missing ASCII scissor divider 8<")

        let bytes = Array(ThermalLabelEngine.buildESCPOS(
            document: ticketsDoc,
            settings: makeSettings(paperWidth: .mm80, appLanguage: .english)
        ))
        XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40])
        for serial in expectedSerials {
            XCTAssertTrue(containsUTF8(bytes, serial), "ESC/POS payload missing ticket serial \(serial)")
        }
        XCTAssertTrue(containsUTF8(bytes, "8<"), "ESC/POS payload missing ASCII scissor divider 8<")
        XCTAssertEqual(countOccurrences(bytes, of: qrPrintSequence), 5)

        // Init clamping (1...20)
        XCTAssertEqual(ThermalLabelDocument(kind: .tearOffTicket, ticketCount: 0).ticketCount, 1)
        XCTAssertEqual(ThermalLabelDocument(kind: .tearOffTicket, ticketCount: -12).ticketCount, 1)
        XCTAssertEqual(ThermalLabelDocument(kind: .tearOffTicket, ticketCount: 25).ticketCount, 20)
        XCTAssertEqual(ThermalLabelDocument(kind: .tearOffTicket, ticketCount: 999).ticketCount, 20)

        // Engine clamping even when property is mutated directly post-init
        var directLow = ticketsDoc
        directLow.ticketCount = 0
        let lowBytes = Array(ThermalLabelEngine.buildESCPOS(
            document: directLow,
            settings: makeSettings(paperWidth: .mm80, appLanguage: .english)
        ))
        XCTAssertEqual(countOccurrences(lowBytes, of: qrPrintSequence), 1)

        var directHigh = ticketsDoc
        directHigh.ticketCount = 25
        let highBytes = Array(ThermalLabelEngine.buildESCPOS(
            document: directHigh,
            settings: makeSettings(paperWidth: .mm80, appLanguage: .english)
        ))
        XCTAssertEqual(countOccurrences(highBytes, of: qrPrintSequence), 20)
        XCTAssertTrue(containsUTF8(highBytes, "#020"))
        XCTAssertFalse(containsUTF8(highBytes, "#021"))
    }

    // MARK: - Width Caps Across Languages

    func testAllLabelKindsAndLanguagesFit80mmAnd58mmWidths() {
        let prepDate = makeUTCDate(year: 2026, month: 12, day: 25)
        for language in AppLanguage.allCases {
            let base = ThermalLabelDocument.defaultDocument(for: language)
            for kind in ThermalLabelKind.allCases {
                var doc = base
                doc.kind = kind
                doc.prepDate = prepDate
                doc.allergens = "Gluten, Soy, Sesame, Peanuts, Tree Nuts"
                doc.ticketCount = 3

                for width in PaperWidth.allCases {
                    let lines = ThermalLabelEngine.previewLines(for: doc, paperWidth: width, language: language)
                    XCTAssertFalse(lines.isEmpty, "\(kind) \(language) \(width) produced empty preview")
                    for renderedLine in lines {
                        XCTAssertLessThanOrEqual(
                            renderedLine.count,
                            width.charactersPerLineFontA,
                            "\(kind) \(language) \(width) exceeded Font A width (\(width.charactersPerLineFontA)): \"\(renderedLine)\""
                        )
                    }
                }
            }
        }
    }

    // MARK: - Localized ESC/POS Sanity

    func testBuildESCPOSLocalizedHeadersInEN_DE_RU() {
        let cases: [(AppLanguage, String, String, String, String)] = [
            (.english, "*** FRAGILE ***", "EXPIRY LABEL", "EVENT BADGE", "STUB"),
            (.german, "*** ZERBRECHLICH ***", "HALTBARKEITSETIKETT", "NAMENSSCHILD", "ABRISS"),
            (.russian, "*** ХРУПКОЕ ***", "СРОК ХРАНЕНИЯ", "БЕЙДЖ УЧАСТНИКА", "КОРЕШОК")
        ]

        for (language, boxMarker, expiryMarker, badgeMarker, ticketMarker) in cases {
            let settings = makeSettings(paperWidth: .mm58, codePage: .utf8, appLanguage: language)
            var doc = ThermalLabelDocument.defaultDocument(for: language)
            doc.ticketCount = 1

            doc.kind = .storageBox
            XCTAssertTrue(containsUTF8(Array(ThermalLabelEngine.buildESCPOS(document: doc, settings: settings)), boxMarker))

            doc.kind = .fridgeExpiry
            XCTAssertTrue(containsUTF8(Array(ThermalLabelEngine.buildESCPOS(document: doc, settings: settings)), expiryMarker))

            doc.kind = .nameBadge
            XCTAssertTrue(containsUTF8(Array(ThermalLabelEngine.buildESCPOS(document: doc, settings: settings)), badgeMarker))

            doc.kind = .tearOffTicket
            XCTAssertTrue(containsUTF8(Array(ThermalLabelEngine.buildESCPOS(document: doc, settings: settings)), ticketMarker))
        }
    }

    // MARK: - Codable ISO8601 & Partial Decode

    func testCodableISO8601RoundtripAndPartialDecodeDefaults() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let original = ThermalLabelDocument(
            kind: .tearOffTicket,
            boxCode: "BOX-99",
            boxCategory: "Studio",
            boxItems: "Cables\nAdapters",
            isFragile: false,
            isThisSideUp: false,
            boxIncludeQR: false,
            itemName: "Oat Milk",
            prepDate: makeUTCDate(year: 2024, month: 2, day: 29, hour: 12),
            shelfLifeDays: 10,
            storageCondition: .pantry,
            allergens: "Oats",
            badgeFullName: "Samira Patel",
            badgeRole: "Host",
            badgeOrg: "Maker Fair",
            badgeHandle: "@samira",
            badgeQRPayload: "https://example.com/samira",
            ticketEventTitle: "Workshop",
            ticketDateText: "Sun 14:00",
            ticketVenueOrSeat: "Lab 3",
            ticketSerialPrefix: "WS-",
            ticketSerialStart: 101,
            ticketCount: 6,
            ticketIncludeQR: false
        )

        let data = try encoder.encode(original)
        let jsonText = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(jsonText.contains("2024-02-29T12:00:00Z"))

        let decoded = try decoder.decode(ThermalLabelDocument.self, from: data)
        XCTAssertEqual(decoded, original)

        let emptyJSON = Data("{}".utf8)
        let defaultDecoded = try decoder.decode(ThermalLabelDocument.self, from: emptyJSON)
        let fallback = ThermalLabelDocument.defaultDocument(for: .english)
        XCTAssertEqual(defaultDecoded.kind, fallback.kind)
        XCTAssertEqual(defaultDecoded.boxCode, fallback.boxCode)
        XCTAssertEqual(defaultDecoded.shelfLifeDays, fallback.shelfLifeDays)
        XCTAssertEqual(defaultDecoded.ticketCount, fallback.ticketCount)
        XCTAssertEqual(defaultDecoded.storageCondition, fallback.storageCondition)

        let clampedPartialJSON = Data(#"{"kind":"tearOffTicket","ticketCount":99,"shelfLifeDays":-4}"#.utf8)
        let clampedDecoded = try decoder.decode(ThermalLabelDocument.self, from: clampedPartialJSON)
        XCTAssertEqual(clampedDecoded.kind, .tearOffTicket)
        XCTAssertEqual(clampedDecoded.ticketCount, 20)
        XCTAssertEqual(clampedDecoded.shelfLifeDays, 0)
        XCTAssertEqual(clampedDecoded.boxCode, fallback.boxCode)
    }

    // MARK: - Trailing Cut Toggle

    func testIncludeTrailingCutBehaviorForAllKindsAndWidths() {
        for kind in ThermalLabelKind.allCases {
            var doc = ThermalLabelDocument.defaultDocument(for: .english)
            doc.kind = kind
            doc.ticketCount = 2

            for width in PaperWidth.allCases {
                let partialBytes = Array(ThermalLabelEngine.buildESCPOS(
                    document: doc,
                    settings: makeSettings(paperWidth: width, autoCut: true, cutMode: .partial),
                    includeTrailingCut: true
                ))
                XCTAssertEqual(Array(partialBytes.prefix(2)), [0x1B, 0x40], "\(kind) \(width) missing ESC @")
                XCTAssertEqual(Array(partialBytes.suffix(4)), partialCutSequence, "\(kind) \(width) missing partial cut")

                let fullBytes = Array(ThermalLabelEngine.buildESCPOS(
                    document: doc,
                    settings: makeSettings(paperWidth: width, autoCut: true, cutMode: .full),
                    includeTrailingCut: true
                ))
                XCTAssertEqual(Array(fullBytes.suffix(4)), fullCutSequence, "\(kind) \(width) missing full cut")

                let suppressedBytes = Array(ThermalLabelEngine.buildESCPOS(
                    document: doc,
                    settings: makeSettings(paperWidth: width, autoCut: true, cutMode: .partial),
                    includeTrailingCut: false
                ))
                XCTAssertEqual(Array(suppressedBytes.prefix(2)), [0x1B, 0x40])
                XCTAssertFalse(
                    containsSequence(suppressedBytes, [0x1D, 0x56, 0x42]),
                    "\(kind) \(width) emitted partial GS V when includeTrailingCut is false"
                )
                XCTAssertFalse(
                    containsSequence(suppressedBytes, [0x1D, 0x56, 0x41]),
                    "\(kind) \(width) emitted full GS V when includeTrailingCut is false"
                )

                let autoCutOffBytes = Array(ThermalLabelEngine.buildESCPOS(
                    document: doc,
                    settings: makeSettings(paperWidth: width, autoCut: false, cutMode: .partial),
                    includeTrailingCut: true
                ))
                XCTAssertFalse(containsSequence(autoCutOffBytes, [0x1D, 0x56, 0x42]))
                XCTAssertFalse(containsSequence(autoCutOffBytes, [0x1D, 0x56, 0x41]))
            }
        }
    }
}
