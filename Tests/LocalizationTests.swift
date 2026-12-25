import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class LocalizationTests: XCTestCase {

    // MARK: - Helpers

    private let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeSettings(
        language: AppLanguage = .english,
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial,
        codePage: ESCPOSCodePage? = nil
    ) -> PrinterSettings {
        var settings = PrinterSettings.default
        settings.appLanguage = language
        settings.paperWidth = paperWidth
        settings.autoCut = autoCut
        settings.cutMode = cutMode
        settings.codePage = codePage ?? language.recommendedCodePage
        return settings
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

    private func assertLinesFit(
        _ lines: [String],
        paperWidth: PaperWidth,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let maxColumns = paperWidth.charactersPerLineFontA
        XCTAssertFalse(lines.isEmpty, "\(context): expected non-empty lines", file: file, line: line)
        for (index, text) in lines.enumerated() {
            XCTAssertLessThanOrEqual(
                text.count,
                maxColumns,
                "\(context) line \(index) exceeds \(maxColumns) cols (\(text.count)): '\(text)'",
                file: file,
                line: line
            )
        }
    }

    private func extractLetterGrid(from lines: [String]) -> [[Character]] {
        let candidateRows = lines.compactMap { line -> [Character]? in
            let letters = line.uppercased().filter { $0.isLetter }
            return letters.count >= 8 ? Array(letters) : nil
        }
        let grouped = Dictionary(grouping: candidateRows, by: { $0.count })
        return grouped.max(by: { $0.value.count < $1.value.count })?.value ?? []
    }

    private func gridContainsWord(_ word: String, in grid: [[Character]]) -> Bool {
        let chars = Array(word.uppercased())
        guard !chars.isEmpty, !grid.isEmpty else { return false }
        let rows = grid.count
        let cols = grid[0].count
        let directions: [(Int, Int)] = [
            (0, 1), (0, -1), (1, 0), (-1, 0),
            (1, 1), (1, -1), (-1, 1), (-1, -1)
        ]

        for r in 0..<rows {
            for c in 0..<cols where grid[r][c] == chars[0] {
                for (dr, dc) in directions {
                    var matched = true
                    for i in 1..<chars.count {
                        let nr = r + dr * i
                        let nc = c + dc * i
                        if nr < 0 || nr >= rows || nc < 0 || nc >= cols || grid[nr][nc] != chars[i] {
                            matched = false
                            break
                        }
                    }
                    if matched { return true }
                }
            }
        }
        return false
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
        return (black: black, white: bitmap.width * bitmap.height - black)
    }

    // MARK: - AppLanguage

    func testAppLanguageCasesNamesAndRecommendedCodePages() {
        XCTAssertEqual(AppLanguage.allCases.count, 3)
        XCTAssertEqual(AppLanguage.allCases, [.english, .german, .russian])

        XCTAssertEqual(AppLanguage.english.rawValue, "en")
        XCTAssertEqual(AppLanguage.german.rawValue, "de")
        XCTAssertEqual(AppLanguage.russian.rawValue, "ru")

        XCTAssertEqual(AppLanguage.english.id, "en")
        XCTAssertEqual(AppLanguage.german.id, "de")
        XCTAssertEqual(AppLanguage.russian.id, "ru")

        XCTAssertEqual(AppLanguage.english.nativeDisplayName, "English")
        XCTAssertEqual(AppLanguage.german.nativeDisplayName, "Deutsch")
        XCTAssertEqual(AppLanguage.russian.nativeDisplayName, "Русский")

        XCTAssertEqual(AppLanguage.english.shortCode, "EN")
        XCTAssertEqual(AppLanguage.german.shortCode, "DE")
        XCTAssertEqual(AppLanguage.russian.shortCode, "RU")

        XCTAssertEqual(AppLanguage.english.localeIdentifier, "en")
        XCTAssertEqual(AppLanguage.german.localeIdentifier, "de")
        XCTAssertEqual(AppLanguage.russian.localeIdentifier, "ru")

        XCTAssertFalse(AppLanguage.english.flag.isEmpty)
        XCTAssertFalse(AppLanguage.german.flag.isEmpty)
        XCTAssertFalse(AppLanguage.russian.flag.isEmpty)

        XCTAssertEqual(AppLanguage.english.recommendedCodePage, .wpc1252)
        XCTAssertEqual(AppLanguage.german.recommendedCodePage, .wpc1252)
        XCTAssertEqual(AppLanguage.russian.recommendedCodePage, .cp866)
    }

    // MARK: - L10nKey Parity & Helpers

    func testL10nKeyParityAndTroubleshootingSteps() {
        let allKeys = L10nKey.allCases
        XCTAssertEqual(allKeys.count, 56, "Expected exactly 56 L10nKey cases")

        let tables: [(AppLanguage, [L10nKey: String])] = [
            (.english, StringsEN.table),
            (.german, StringsDE.table),
            (.russian, StringsRU.table)
        ]

        for (language, table) in tables {
            XCTAssertEqual(table.count, allKeys.count, "\(language) table count mismatch")
            for key in allKeys {
                let value = table[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                XCTAssertFalse(value.isEmpty, "Missing or empty value for \(key.rawValue) in \(language)")
                XCTAssertEqual(L10n.t(key, language), table[key], "L10n.t mismatch for \(key.rawValue) in \(language)")
            }
        }

        XCTAssertEqual(L10n.pick(en: "One", de: "Eins", ru: "Один", language: .english), "One")
        XCTAssertEqual(L10n.pick(en: "One", de: "Eins", ru: "Один", language: .german), "Eins")
        XCTAssertEqual(L10n.pick(en: "One", de: "Eins", ru: "Один", language: .russian), "Один")

        let enSelfTest = L10n.tmm30SelfTestSteps(for: .english)
        let deSelfTest = L10n.tmm30SelfTestSteps(for: .german)
        let ruSelfTest = L10n.tmm30SelfTestSteps(for: .russian)
        XCTAssertEqual(enSelfTest.count, 4)
        XCTAssertEqual(deSelfTest.count, enSelfTest.count)
        XCTAssertEqual(ruSelfTest.count, enSelfTest.count)
        XCTAssertEqual(deSelfTest.map(\.id), enSelfTest.map(\.id))
        XCTAssertEqual(ruSelfTest.map(\.id), enSelfTest.map(\.id))

        let enStatus = L10n.tmm30StatusSheetSteps(for: .english)
        let deStatus = L10n.tmm30StatusSheetSteps(for: .german)
        let ruStatus = L10n.tmm30StatusSheetSteps(for: .russian)
        XCTAssertEqual(enStatus.count, 3)
        XCTAssertEqual(deStatus.count, enStatus.count)
        XCTAssertEqual(ruStatus.count, enStatus.count)
        XCTAssertEqual(deStatus.map(\.id), enStatus.map(\.id))
        XCTAssertEqual(ruStatus.map(\.id), enStatus.map(\.id))

        for step in enSelfTest + deSelfTest + ruSelfTest + enStatus + deStatus + ruStatus {
            XCTAssertFalse(step.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(step.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(step.icon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    func testLocalizedEnumDisplayNames() {
        for language in AppLanguage.allCases {
            for width in PaperWidth.allCases {
                XCTAssertFalse(width.displayName(for: language).isEmpty)
            }
            for cutMode in CutMode.allCases {
                XCTAssertFalse(cutMode.displayName(for: language).isEmpty)
            }
            for pin in CashDrawerPin.allCases {
                XCTAssertFalse(pin.displayName(for: language).isEmpty)
            }
            for algo in DitheringAlgorithm.allCases {
                XCTAssertFalse(algo.displayName(for: language).isEmpty)
            }
            for darkness in PrintDarkness.allCases {
                XCTAssertFalse(darkness.displayName(for: language).isEmpty)
            }
            for codePage in ESCPOSCodePage.allCases {
                XCTAssertFalse(codePage.displayName(for: language).isEmpty)
            }
            for transport in PrinterTransportType.allCases {
                XCTAssertFalse(transport.displayName(for: language).isEmpty)
            }
            for badge in PrinterHealthBadge.allCases {
                XCTAssertFalse(badge.displayTitle(for: language).isEmpty)
            }
            for kind in PuzzleKind.allCases {
                XCTAssertFalse(kind.displayName(for: language).isEmpty)
            }
            for diff in PuzzleDifficulty.allCases {
                XCTAssertFalse(diff.displayName(for: language).isEmpty)
            }
            for theme in WordSearchTheme.allCases {
                XCTAssertFalse(theme.displayName(for: language).isEmpty)
                XCTAssertFalse(theme.words(for: language).isEmpty)
            }
            for kind in CalendarFunKind.allCases {
                XCTAssertFalse(kind.displayName(for: language).isEmpty)
            }
            for orientation in BannerOrientation.allCases {
                XCTAssertFalse(orientation.displayName(for: language).isEmpty)
            }
            for decoration in BannerDecoration.allCases {
                XCTAssertFalse(decoration.displayName(for: language).isEmpty)
            }
        }

        for badge in PrinterHealthBadge.allCases {
            let status = PrinterHealthStatus.simulated(badge)
            for language in AppLanguage.allCases {
                XCTAssertFalse(status.summaryMessage(for: language).isEmpty)
            }
        }
    }

    // MARK: - ESC/POS Code Page CP866 & Encoding

    func testCP866CodePageCommand() {
        XCTAssertEqual(ESCPOSCodePage.cp866.rawValue, 17)
        XCTAssertEqual(ESCPOSCodePage.cp866.rawValue, 0x11)
        XCTAssertEqual(ESCPOSCodePage.cp866.id, 17)
        XCTAssertFalse(ESCPOSCodePage.cp866.displayName.isEmpty)

        var builder = ESCPOSBuilder(paperWidth: .mm80)
        builder.codePage(.cp866)
        XCTAssertEqual(builder.currentCodePage, .cp866)
        XCTAssertEqual(Array(builder.build()), [0x1B, 0x74, 0x11])
    }

    func testPC866CyrillicExactByteEncoding() {
        let singleCases: [(String, UInt8)] = [
            ("А", 0x80),
            ("П", 0x8F),
            ("Р", 0x90),
            ("Я", 0x9F),
            ("а", 0xA0),
            ("п", 0xAF),
            ("р", 0xE0),
            ("я", 0xEF),
            ("Ё", 0xF0),
            ("ё", 0xF1),
            ("°", 0xF8),
            ("·", 0xFA),
            ("№", 0xFC),
            ("\u{00A0}", 0xFF)
        ]

        for (char, expectedByte) in singleCases {
            let encoded = Array(TextLayoutEngine.encodeText(char, codePage: .cp866))
            XCTAssertEqual(encoded, [expectedByte], "PC866 byte mismatch for '\(char)'")
        }

        // "Привет" = П(0x8F) р(0xE0) и(0xA8) в(0xA2) е(0xA5) т(0xE2)
        let privet = Array(TextLayoutEngine.encodeText("Привет", codePage: .cp866))
        XCTAssertEqual(privet, [0x8F, 0xE0, 0xA8, 0xA2, 0xA5, 0xE2])

        // Euro sign falls back to ASCII "EUR" on CP866.
        let euroFallback = Array(TextLayoutEngine.encodeText("€", codePage: .cp866))
        XCTAssertEqual(euroFallback, Array("EUR".utf8))
    }

    func testWPC1252GermanUmlautExactByteEncoding() {
        let singleCases: [(String, UInt8)] = [
            ("ä", 0xE4),
            ("ö", 0xF6),
            ("ü", 0xFC),
            ("Ä", 0xC4),
            ("Ö", 0xD6),
            ("Ü", 0xDC),
            ("ß", 0xDF),
            ("€", 0x80)
        ]

        for (char, expectedByte) in singleCases {
            let encoded = Array(TextLayoutEngine.encodeText(char, codePage: .wpc1252))
            XCTAssertEqual(encoded, [expectedByte], "WPC1252 byte mismatch for '\(char)'")
        }

        let combined = Array(TextLayoutEngine.encodeText("äöüÄÖÜß", codePage: .wpc1252))
        XCTAssertEqual(combined, [0xE4, 0xF6, 0xFC, 0xC4, 0xD6, 0xDC, 0xDF])
    }

    func testCyrillicTransliterationFallbackOnLatinCodePages() {
        for codePage in [ESCPOSCodePage.wpc1252, .cp437, .cp858] {
            let bytes = Array(TextLayoutEngine.encodeText("Привет", codePage: codePage))
            XCTAssertFalse(bytes.isEmpty, "Expected non-empty transliteration for \(codePage)")
            XCTAssertFalse(bytes.contains(0x3F), "Unexpected '?' byte in \(codePage) transliteration: \(bytes)")
            XCTAssertTrue(
                bytes.allSatisfy { $0 >= 0x20 && $0 <= 0x7E },
                "Expected printable ASCII transliteration for \(codePage), got \(bytes)"
            )
            let transliterated = String(bytes: bytes, encoding: .ascii) ?? ""
            XCTAssertTrue(
                transliterated.lowercased().contains("privet"),
                "Expected 'Привет' transliteration to resemble 'Privet' for \(codePage), got '\(transliterated)'"
            )
        }
    }

    // MARK: - Localized ThermalPuzzleEngine

    func testLocalizedPuzzlesGermanAndRussianFitAndAnswerKey() {
        let seed: UInt64 = 0x2026_1224_0001
        let expectedHeaders: [(AppLanguage, String)] = [
            (.english, "ANSWER KEY"),
            (.german, "LÖSUNG"),
            (.russian, "ОТВЕТЫ")
        ]

        for (language, expectedKey) in expectedHeaders {
            for width in PaperWidth.allCases {
                for kind in [PuzzleKind.sudoku4x4, .sudoku9x9, .maze] {
                    let puzzle = ThermalPuzzleEngine.generate(
                        kind: kind,
                        difficulty: .medium,
                        paperWidth: width,
                        seed: seed,
                        language: language
                    )
                    assertLinesFit(puzzle.puzzleLines, paperWidth: width, context: "\(kind) puzzle \(language) \(width)")
                    assertLinesFit(puzzle.hintLines, paperWidth: width, context: "\(kind) hints \(language) \(width)")
                    assertLinesFit(puzzle.solutionLines, paperWidth: width, context: "\(kind) solution \(language) \(width)")

                    if kind == .maze {
                        let text = puzzle.puzzleLines.joined(separator: "\n")
                        XCTAssertTrue(text.contains("S"))
                        XCTAssertTrue(text.contains("E"))
                    }
                }
            }

            let sample = ThermalPuzzleEngine.generate(
                kind: .sudoku4x4,
                difficulty: .easy,
                paperWidth: .mm80,
                seed: seed,
                language: language
            )
            let settings = makeSettings(language: language, paperWidth: .mm80, autoCut: true, cutMode: .partial)
            let encodedKey = Array(TextLayoutEngine.encodeText(expectedKey, codePage: settings.codePage))

            let withSolution = Array(ThermalPuzzleEngine.buildESCPOS(
                puzzle: sample,
                includeSolution: true,
                settings: settings
            ))
            XCTAssertTrue(withSolution.starts(with: [0x1B, 0x40]), "Missing ESC @ for \(language)")
            XCTAssertEqual(Array(withSolution.suffix(4)), [0x1D, 0x56, 0x42, 0x00], "Missing GS V for \(language)")
            XCTAssertTrue(
                containsSequence(withSolution, encodedKey),
                "Expected localized answer key '\(expectedKey)' encoded in \(settings.codePage) for \(language)"
            )

            let withoutSolution = Array(ThermalPuzzleEngine.buildESCPOS(
                puzzle: sample,
                includeSolution: false,
                settings: settings
            ))
            XCTAssertFalse(
                containsSequence(withoutSolution, encodedKey),
                "Unexpected answer key '\(expectedKey)' when includeSolution == false for \(language)"
            )
        }
    }

    func testLocalizedWordSearchGermanUmlautsAndCyrillic() {
        let germanUmlauts = Set("ÄÖÜ")
        let cyrillicLetters = Set("АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ")

        for width in PaperWidth.allCases {
            let deCustom = ["KÜCHE", "ÄPFEL", "ÖFEN", "BÄCKER"]
            let dePuzzle = ThermalPuzzleEngine.generate(
                kind: .wordSearch,
                difficulty: .easy,
                theme: .kitchen,
                customWords: deCustom,
                paperWidth: width,
                seed: 700_001,
                language: .german
            )
            assertLinesFit(dePuzzle.puzzleLines, paperWidth: width, context: "DE wordSearch puzzle \(width)")
            assertLinesFit(dePuzzle.hintLines, paperWidth: width, context: "DE wordSearch hints \(width)")
            assertLinesFit(dePuzzle.solutionLines, paperWidth: width, context: "DE wordSearch solution \(width)")

            let deGrid = extractLetterGrid(from: dePuzzle.puzzleLines)
            let expectedSize = (width == .mm80) ? 12 : 10
            XCTAssertEqual(deGrid.count, expectedSize)
            XCTAssertEqual(deGrid.first?.count, expectedSize)
            let deHints = dePuzzle.hintLines.dropFirst().joined(separator: " ")
            for word in deCustom {
                XCTAssertTrue(deHints.contains(word), "German hint bank missing '\(word)': \(deHints)")
                XCTAssertTrue(gridContainsWord(word, in: deGrid), "German grid missing '\(word)'")
            }
            XCTAssertTrue(
                deGrid.flatMap { $0 }.contains { germanUmlauts.contains($0) },
                "German word search grid should contain umlaut characters for \(width)"
            )

            let ruCustom = ["КОФЕ", "ЧАЙ", "МОЛОКО", "САХАР"]
            let ruPuzzle = ThermalPuzzleEngine.generate(
                kind: .wordSearch,
                difficulty: .easy,
                theme: .coffee,
                customWords: ruCustom,
                paperWidth: width,
                seed: 700_002,
                language: .russian
            )
            assertLinesFit(ruPuzzle.puzzleLines, paperWidth: width, context: "RU wordSearch puzzle \(width)")
            assertLinesFit(ruPuzzle.hintLines, paperWidth: width, context: "RU wordSearch hints \(width)")
            assertLinesFit(ruPuzzle.solutionLines, paperWidth: width, context: "RU wordSearch solution \(width)")

            let ruGrid = extractLetterGrid(from: ruPuzzle.puzzleLines)
            XCTAssertEqual(ruGrid.count, expectedSize)
            XCTAssertEqual(ruGrid.first?.count, expectedSize)
            let ruHints = ruPuzzle.hintLines.dropFirst().joined(separator: " ")
            for word in ruCustom {
                XCTAssertTrue(ruHints.contains(word), "Russian hint bank missing '\(word)': \(ruHints)")
                XCTAssertTrue(gridContainsWord(word, in: ruGrid), "Russian grid missing '\(word)'")
            }
            XCTAssertTrue(
                ruGrid.flatMap { $0 }.allSatisfy { cyrillicLetters.contains($0) },
                "Russian word search grid should consist of Cyrillic uppercase letters for \(width)"
            )

            // Also verify themed non-custom generation uses localized words and fits.
            for theme in WordSearchTheme.allCases {
                let deThemed = ThermalPuzzleEngine.generate(
                    kind: .wordSearch,
                    difficulty: .medium,
                    theme: theme,
                    paperWidth: width,
                    seed: 800_001,
                    language: .german
                )
                assertLinesFit(deThemed.puzzleLines, paperWidth: width, context: "DE themed \(theme) puzzle \(width)")
                assertLinesFit(deThemed.hintLines, paperWidth: width, context: "DE themed \(theme) hints \(width)")

                let ruThemed = ThermalPuzzleEngine.generate(
                    kind: .wordSearch,
                    difficulty: .medium,
                    theme: theme,
                    paperWidth: width,
                    seed: 800_002,
                    language: .russian
                )
                assertLinesFit(ruThemed.puzzleLines, paperWidth: width, context: "RU themed \(theme) puzzle \(width)")
                assertLinesFit(ruThemed.hintLines, paperWidth: width, context: "RU themed \(theme) hints \(width)")
            }
        }
    }

    // MARK: - Localized ThermalCalendarEngine

    func testLocalizedCalendarMonthAndWeekdaysFitPaperWidth() {
        let deWeekdayMarkers = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
        let ruWeekdayMarkers = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

        for width in PaperWidth.allCases {
            let deCal = ThermalCalendarEngine.calendarLines(
                year: 2026,
                month: 3,
                highlightDay: 14,
                paperWidth: width,
                language: .german
            )
            assertLinesFit(deCal, paperWidth: width, context: "DE calendar March \(width)")
            let deText = deCal.joined(separator: "\n")
            XCTAssertTrue(deText.uppercased().contains("MÄRZ"), "Expected German month 'MÄRZ', got:\n\(deText)")
            for marker in deWeekdayMarkers {
                XCTAssertTrue(deText.contains(marker), "German calendar missing weekday '\(marker)'")
            }
            XCTAssertTrue(deText.contains("[14]"), "German calendar missing highlighted day [14]")

            let ruCal = ThermalCalendarEngine.calendarLines(
                year: 2026,
                month: 2,
                highlightDay: 14,
                paperWidth: width,
                language: .russian
            )
            assertLinesFit(ruCal, paperWidth: width, context: "RU calendar Feb \(width)")
            let ruText = ruCal.joined(separator: "\n")
            XCTAssertTrue(ruText.uppercased().contains("ФЕВРАЛЬ"), "Expected Russian month 'ФЕВРАЛЬ', got:\n\(ruText)")
            for marker in ruWeekdayMarkers {
                XCTAssertTrue(ruText.contains(marker), "Russian calendar missing weekday '\(marker)'")
            }
            XCTAssertTrue(ruText.contains("[14]"), "Russian calendar missing highlighted day [14]")

            let dePlanner = ThermalCalendarEngine.weeklyPlannerLines(
                weekTitle: "",
                paperWidth: width,
                language: .german
            )
            assertLinesFit(dePlanner, paperWidth: width, context: "DE planner \(width)")
            let dePlannerUpper = dePlanner.joined(separator: "\n").uppercased()
            XCTAssertTrue(dePlannerUpper.contains("WOCHENPLANER"))
            for marker in ["MO", "DI", "MI", "DO", "FR", "SA", "SO"] {
                XCTAssertTrue(dePlannerUpper.contains(marker), "DE planner missing '\(marker)'")
            }

            let ruPlanner = ThermalCalendarEngine.weeklyPlannerLines(
                weekTitle: "",
                paperWidth: width,
                language: .russian
            )
            assertLinesFit(ruPlanner, paperWidth: width, context: "RU planner \(width)")
            let ruPlannerUpper = ruPlanner.joined(separator: "\n").uppercased()
            XCTAssertTrue(ruPlannerUpper.contains("ПЛАН НЕДЕЛИ"))
            for marker in ["ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ", "ВС"] {
                XCTAssertTrue(ruPlannerUpper.contains(marker), "RU planner missing '\(marker)'")
            }
        }
    }

    func testLocalizedBillSplitESCPOS() {
        for language in [AppLanguage.german, .russian] {
            let input = BillSplitInput.defaultInput(for: language)
            XCTAssertFalse(input.title.isEmpty)
            XCTAssertFalse(input.participantNames.isEmpty)

            for width in PaperWidth.allCases {
                let settings = makeSettings(language: language, paperWidth: width, autoCut: true, cutMode: .partial)
                let bytes = Array(ThermalCalendarEngine.buildBillSplitESCPOS(
                    input: input,
                    settings: settings,
                    now: fixedDate
                ))
                XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40], "Missing ESC @ for \(language) bill split")
                XCTAssertEqual(Array(bytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00], "Missing GS V for \(language) bill split")

                let calBytes = Array(ThermalCalendarEngine.buildMonthCalendarESCPOS(
                    year: 2026,
                    month: 12,
                    highlightDay: 24,
                    title: "",
                    notesPrompt: true,
                    settings: settings
                ))
                XCTAssertEqual(Array(calBytes.prefix(2)), [0x1B, 0x40])
                XCTAssertEqual(Array(calBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])

                let plannerBytes = Array(ThermalCalendarEngine.buildWeeklyPlannerESCPOS(
                    weekTitle: "",
                    settings: settings
                ))
                XCTAssertEqual(Array(plannerBytes.prefix(2)), [0x1B, 0x40])
                XCTAssertEqual(Array(plannerBytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
            }
        }
    }

    func testLocalizedFortunesHave28UniqueEntriesEach() {
        for language in [AppLanguage.german, .russian] {
            let first = ThermalCalendarEngine.randomFortune(seed: 999, language: language)
            let repeatCall = ThermalCalendarEngine.randomFortune(seed: 999, language: language)
            XCTAssertEqual(first, repeatCall, "Fortune must be deterministic for \(language)")

            var uniqueQuotes = Set<String>()
            for seed in UInt64(1)...UInt64(800) {
                let fortune = ThermalCalendarEngine.randomFortune(seed: seed, language: language)
                XCTAssertFalse(fortune.quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertFalse(fortune.author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertFalse(fortune.mood.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertEqual(fortune.luckyNumbers.count, 6)
                XCTAssertEqual(Set(fortune.luckyNumbers).count, 6)
                XCTAssertEqual(fortune.luckyNumbers, fortune.luckyNumbers.sorted())
                XCTAssertTrue(fortune.luckyNumbers.allSatisfy { (1...59).contains($0) })
                uniqueQuotes.insert(fortune.quote)
            }

            XCTAssertEqual(uniqueQuotes.count, 28, "Expected exactly 28 unique fortunes for \(language)")

            let settings = makeSettings(language: language, paperWidth: .mm80, autoCut: true, cutMode: .partial)
            let bytes = Array(ThermalCalendarEngine.buildFortuneESCPOS(
                fortune: first,
                settings: settings,
                now: fixedDate
            ))
            XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40])
            XCTAssertEqual(Array(bytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
        }
    }

    // MARK: - Localized ThermalBannerEngine

    func testLocalizedSidewaysBannerBitmapsGermanAndRussian() {
        let samples: [(language: AppLanguage, text: String, subtitle: String)] = [
            (.german, "FRÖHLICH & SÜSS", "GRÜSSE"),
            (.russian, "ПРИВЕТ МИР", "ДОБРО ПОЖАЛОВАТЬ")
        ]

        for sample in samples {
            for width in PaperWidth.allCases {
                let doc = BannerDocument(
                    text: sample.text,
                    subtitle: sample.subtitle,
                    orientation: .sideways,
                    decoration: .clean,
                    invertColors: false
                )
                let bitmap = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: width)
                XCTAssertEqual(bitmap.width, width.dotWidth, "Banner width mismatch for \(sample.language) \(width)")
                XCTAssertGreaterThan(bitmap.height, 0)
                XCTAssertLessThanOrEqual(bitmap.height, 2400)

                let counts = dotCounts(in: bitmap)
                XCTAssertGreaterThan(counts.black, 0, "Expected non-zero black dots for '\(sample.text)' on \(width)")
                XCTAssertGreaterThan(counts.white, 0, "Expected non-zero white dots for '\(sample.text)' on \(width)")

                let settings = makeSettings(language: sample.language, paperWidth: width, autoCut: true, cutMode: .partial)
                let escpos = Array(ThermalBannerEngine.buildESCPOS(document: doc, settings: settings))
                XCTAssertEqual(Array(escpos.prefix(2)), [0x1B, 0x40])
                XCTAssertTrue(containsSequence(escpos, [0x1D, 0x76, 0x30]))
                XCTAssertEqual(Array(escpos.suffix(4)), [0x1D, 0x56, 0x42, 0x00])
            }
        }

        // Verify every single German special glyph and Russian Cyrillic glyph draws black dots.
        let requiredGlyphs = Array("ÄÖÜßАБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ")
        for glyph in requiredGlyphs {
            let doc = BannerDocument(
                text: String(glyph),
                subtitle: "",
                orientation: .sideways,
                decoration: .clean,
                invertColors: false
            )
            let bitmap = ThermalBannerEngine.renderSidewaysBitmap(document: doc, paperWidth: .mm80)
            XCTAssertEqual(bitmap.width, 576)
            XCTAssertGreaterThan(
                dotCounts(in: bitmap).black,
                0,
                "Missing 5x7 banner glyph for '\(glyph)' (rendered blank)"
            )
        }

        // Default documents per language must be populated and non-empty.
        for language in AppLanguage.allCases {
            let doc = BannerDocument.defaultDocument(for: language)
            XCTAssertFalse(doc.text.isEmpty)
            XCTAssertFalse(doc.subtitle.isEmpty)
        }
    }

    // MARK: - Localized ReceiptTemplateEngine

    func testAllTenTemplatesLocalizedForGermanAndRussian() {
        XCTAssertEqual(BuiltInTemplateKind.allCases.count, 10)

        for language in [AppLanguage.german, .russian] {
            for kind in BuiltInTemplateKind.allCases {
                XCTAssertFalse(kind.title(for: language).isEmpty)
                XCTAssertFalse(kind.subtitle(for: language).isEmpty)
                XCTAssertFalse(kind.category(for: language).isEmpty)

                let document = ReceiptTemplateDocument.preset(kind, language: language)
                XCTAssertEqual(document.kind, kind)
                XCTAssertFalse(document.title.isEmpty)

                for width in PaperWidth.allCases {
                    let partialSettings = makeSettings(language: language, paperWidth: width, autoCut: true, cutMode: .partial)
                    let bytes = Array(ReceiptTemplateEngine.buildESCPOS(
                        document: document,
                        settings: partialSettings,
                        now: fixedDate
                    ))
                    XCTAssertEqual(Array(bytes.prefix(2)), [0x1B, 0x40], "\(kind) \(language) \(width) missing ESC @")
                    XCTAssertEqual(Array(bytes.suffix(4)), [0x1D, 0x56, 0x42, 0x00], "\(kind) \(language) \(width) missing GS V")

                    let fullSettings = makeSettings(language: language, paperWidth: width, autoCut: true, cutMode: .full)
                    let fullBytes = Array(ReceiptTemplateEngine.buildESCPOS(
                        document: document,
                        settings: fullSettings,
                        now: fixedDate
                    ))
                    XCTAssertEqual(Array(fullBytes.prefix(2)), [0x1B, 0x40])
                    XCTAssertEqual(Array(fullBytes.suffix(4)), [0x1D, 0x56, 0x41, 0x00])
                }
            }
        }
    }

    // MARK: - Backwards-Compatible PrinterSettings Decoding

    func testPrinterSettingsBackwardsCompatibleAppLanguageDecoding() throws {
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
            "codePage": 16,
            "printDensityHint": 100,
            "printDarkness": "normal"
        }
        """#.utf8)

        let decoded = try JSONDecoder().decode(PrinterSettings.self, from: legacyJSON)
        XCTAssertEqual(decoded.appLanguage, .english)

        for language in AppLanguage.allCases {
            var updated = decoded
            updated.appLanguage = language
            let roundTripped = try JSONDecoder().decode(PrinterSettings.self, from: JSONEncoder().encode(updated))
            XCTAssertEqual(roundTripped.appLanguage, language)
        }
    }
}
