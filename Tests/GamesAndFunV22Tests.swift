import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class GamesAndFunV22Tests: XCTestCase {

    // MARK: - Helpers

    private func makeSettings(
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial,
        codePage: ESCPOSCodePage = .utf8,
        language: AppLanguage = .english
    ) -> PrinterSettings {
        var settings = PrinterSettings.default
        settings.paperWidth = paperWidth
        settings.autoCut = autoCut
        settings.cutMode = cutMode
        settings.codePage = codePage
        settings.appLanguage = language
        return settings
    }

    private func codePage(for language: AppLanguage) -> ESCPOSCodePage {
        switch language {
        case .english: .cp437
        case .german: .wpc1252
        case .russian: .cp866
        }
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

    private func containsByteSequence(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else { return false }
        for index in 0...(haystack.count - needle.count) {
            if Array(haystack[index..<(index + needle.count)]) == needle {
                return true
            }
        }
        return false
    }

    private func countOccurrences(of substring: String, in text: String) -> Int {
        guard !substring.isEmpty else { return 0 }
        var count = 0
        var searchRange = text.startIndex..<text.endIndex
        while let range = text.range(of: substring, range: searchRange) {
            count += 1
            searchRange = range.upperBound..<text.endIndex
        }
        return count
    }

    private func parseCryptogramKey(from solutionLines: [String], language: AppLanguage) -> [(Character, Character)] {
        let keyHeader: String
        switch language {
        case .english: keyHeader = "Key:"
        case .german: keyHeader = "Schlüssel:"
        case .russian: keyHeader = "Ключ:"
        }
        guard let headerIndex = solutionLines.firstIndex(of: keyHeader) else {
            return []
        }
        let keyTokens = solutionLines[(headerIndex + 1)...]
            .joined(separator: " ")
            .split(whereSeparator: { $0.isWhitespace })
        var pairs: [(Character, Character)] = []
        for token in keyTokens {
            let parts = token.split(separator: "=")
            if parts.count == 2,
               parts[0].count == 1,
               parts[1].count == 1,
               let cipher = parts[0].first,
               let plain = parts[1].first {
                pairs.append((cipher, plain))
            }
        }
        return pairs
    }

    private func extractCipherLines(from puzzleLines: [String]) -> [String] {
        // Format repeats: [writeInLine, cipherLine, ""] followed by "- Author".
        var result: [String] = []
        var idx = 0
        while idx + 1 < puzzleLines.count {
            let line = puzzleLines[idx]
            if line.hasPrefix("- ") {
                break
            }
            if !line.isEmpty {
                result.append(puzzleLines[idx + 1])
                idx += 3
            } else {
                idx += 1
            }
        }
        return result
    }

    // MARK: - Puzzle Metadata & Boundary Seeds

    func testAllEightPuzzleKindsMetadataAndLocalization() {
        let expected: Set<PuzzleKind> = [
            .sudoku4x4, .sudoku9x9, .maze, .wordSearch,
            .battleship, .dotsAndBoxes, .ticTacToe, .cryptogram
        ]
        XCTAssertEqual(Set(PuzzleKind.allCases), expected)
        XCTAssertEqual(PuzzleKind.allCases.count, 8)

        for kind in PuzzleKind.allCases {
            XCTAssertFalse(kind.systemImage.isEmpty, "Missing systemImage for \(kind)")
            for language in AppLanguage.allCases {
                XCTAssertFalse(
                    kind.displayName(for: language).isEmpty,
                    "Missing displayName for \(kind) in \(language)"
                )
            }
        }
    }

    func testBoundarySeedsDoNotTrap() {
        // SplitMix64 is private inside ThermalPuzzleEngine, so exercise boundary seeds
        // across every generator path (guard upperBound > 0 else { return 0 }).
        let boundarySeeds: [UInt64] = [0, 1, UInt64.max]
        for seed in boundarySeeds {
            for kind in PuzzleKind.allCases {
                for width in PaperWidth.allCases {
                    let first = ThermalPuzzleEngine.generate(
                        kind: kind,
                        difficulty: .medium,
                        paperWidth: width,
                        seed: seed,
                        language: .english
                    )
                    let second = ThermalPuzzleEngine.generate(
                        kind: kind,
                        difficulty: .medium,
                        paperWidth: width,
                        seed: seed,
                        language: .english
                    )
                    XCTAssertEqual(first, second, "Seed \(seed) not deterministic for \(kind) \(width)")
                    assertLinesFit(first.puzzleLines, paperWidth: width, context: "\(kind) seed \(seed) \(width)")
                    assertLinesFit(first.hintLines, paperWidth: width, context: "\(kind) hints seed \(seed) \(width)")
                    assertLinesFit(first.solutionLines, paperWidth: width, context: "\(kind) solution seed \(seed) \(width)")
                }
            }
        }
    }

    // MARK: - Battleship

    func testBattleshipGridsTearLineShipCountsAndESCPOS() {
        let seed: UInt64 = 0xBA77_1E54_1901
        let expectedCellsPerPlayer: [(PuzzleDifficulty, Int)] = [
            (.easy, 7),    // [3, 2, 2]
            (.medium, 11), // [4, 3, 2, 2]
            (.hard, 17)    // [5, 4, 3, 3, 2]
        ]

        for language in AppLanguage.allCases {
            let cutMarker: String
            let p1Header: String
            let p2Header: String
            let keyHeader: String
            let solutionPrefix1: String
            let solutionPrefix2: String
            switch language {
            case .english:
                cutMarker = "8< CUT HERE"
                p1Header = "PLAYER 1 - YOUR FLEET (#)"
                p2Header = "PLAYER 2 - YOUR FLEET (#)"
                keyHeader = "ANSWER KEY"
                solutionPrefix1 = "P1 Fleet:"
                solutionPrefix2 = "P2 Fleet:"
            case .german:
                cutMarker = "8< HIER SCHNEIDEN"
                p1Header = "SPIELER 1 - EIGENE FLOTTE (#)"
                p2Header = "SPIELER 2 - EIGENE FLOTTE (#)"
                keyHeader = "LÖSUNG"
                solutionPrefix1 = "S1 Flotte:"
                solutionPrefix2 = "S2 Flotte:"
            case .russian:
                cutMarker = "8< ОТРЕЗАТЬ ЗДЕСЬ"
                p1Header = "ИГРОК 1 - ВАШ ФЛОТ (#)"
                p2Header = "ИГРОК 2 - ВАШ ФЛОТ (#)"
                keyHeader = "ОТВЕТЫ"
                solutionPrefix1 = "И1 Флот:"
                solutionPrefix2 = "И2 Флот:"
            }

            for width in PaperWidth.allCases {
                for (difficulty, cellsPerFleet) in expectedCellsPerPlayer {
                    let gameA = ThermalPuzzleEngine.generate(
                        kind: .battleship,
                        difficulty: difficulty,
                        paperWidth: width,
                        seed: seed,
                        language: language
                    )
                    let gameB = ThermalPuzzleEngine.generate(
                        kind: .battleship,
                        difficulty: difficulty,
                        paperWidth: width,
                        seed: seed,
                        language: language
                    )
                    XCTAssertEqual(gameA, gameB)
                    XCTAssertEqual(gameA.kind, .battleship)

                    assertLinesFit(gameA.puzzleLines, paperWidth: width, context: "battleship puzzle \(language) \(width) \(difficulty)")
                    assertLinesFit(gameA.hintLines, paperWidth: width, context: "battleship hints \(language) \(width) \(difficulty)")
                    assertLinesFit(gameA.solutionLines, paperWidth: width, context: "battleship solution \(language) \(width) \(difficulty)")

                    let joinedPuzzle = gameA.puzzleLines.joined(separator: "\n")
                    XCTAssertTrue(joinedPuzzle.contains(p1Header), "Missing P1 fleet header in \(language)")
                    XCTAssertTrue(joinedPuzzle.contains(p2Header), "Missing P2 fleet header in \(language)")
                    XCTAssertTrue(joinedPuzzle.contains(cutMarker), "Missing ASCII 8< tear-off line in \(language)")
                    XCTAssertFalse(joinedPuzzle.contains("\u{2702}"), "Must use ASCII 8< instead of unmapped U+2702 scissors")

                    // Only count '#' inside grid rows (lines containing '|' borders), not header "(#)" markers.
                    let shipCellCount = gameA.puzzleLines
                        .filter { $0.contains("|") }
                        .reduce(0) { total, row in total + row.filter { $0 == "#" }.count }
                    XCTAssertEqual(
                        shipCellCount,
                        cellsPerFleet * 2,
                        "Expected \(cellsPerFleet * 2) '#' cells for \(difficulty) \(width) \(language)"
                    )

                    let joinedSolution = gameA.solutionLines.joined(separator: " ")
                    XCTAssertTrue(joinedSolution.contains(solutionPrefix1))
                    XCTAssertTrue(joinedSolution.contains(solutionPrefix2))
                }
            }

            let sample = ThermalPuzzleEngine.generate(
                kind: .battleship,
                difficulty: .easy,
                paperWidth: .mm80,
                seed: seed,
                language: language
            )
            let withKey = Array(ThermalPuzzleEngine.buildESCPOS(
                puzzle: sample,
                includeSolution: true,
                settings: makeSettings(paperWidth: .mm80, autoCut: true, codePage: .utf8, language: language)
            ))
            XCTAssertTrue(withKey.starts(with: [0x1B, 0x40]))
            XCTAssertTrue(containsByteSequence(withKey, [0x1D, 0x56, 0x42, 0x00]))
            XCTAssertTrue(containsByteSequence(withKey, Array("8<".utf8)))
            XCTAssertTrue(containsByteSequence(withKey, Array(keyHeader.utf8)))

            let withoutKey = Array(ThermalPuzzleEngine.buildESCPOS(
                puzzle: sample,
                includeSolution: false,
                settings: makeSettings(paperWidth: .mm58, autoCut: false, codePage: .utf8, language: language)
            ))
            XCTAssertTrue(withoutKey.starts(with: [0x1B, 0x40]))
            XCTAssertFalse(containsByteSequence(withoutKey, [0x1D, 0x56]))
            XCTAssertFalse(containsByteSequence(withoutKey, Array(keyHeader.utf8)))
        }
    }

    // MARK: - Dots & Boxes

    func testDotsAndBoxesGridsWidthsAndScoreboard() {
        let seed: UInt64 = 0xD075_0B0E_2026
        let specs: [(PaperWidth, PuzzleDifficulty, Int, Int)] = [
            (.mm80, .easy, 4, 4),
            (.mm80, .medium, 6, 6),
            (.mm80, .hard, 8, 7),
            (.mm58, .easy, 4, 4),
            (.mm58, .medium, 5, 5),
            (.mm58, .hard, 6, 6)
        ]

        for language in AppLanguage.allCases {
            let p1Token: String
            let p2Token: String
            switch language {
            case .english: (p1Token, p2Token) = ("P1:", "P2:")
            case .german: (p1Token, p2Token) = ("S1:", "S2:")
            case .russian: (p1Token, p2Token) = ("И1:", "И2:")
            }

            for (width, difficulty, boxCols, boxRows) in specs {
                let sheetA = ThermalPuzzleEngine.generate(
                    kind: .dotsAndBoxes,
                    difficulty: difficulty,
                    paperWidth: width,
                    seed: seed,
                    language: language
                )
                let sheetB = ThermalPuzzleEngine.generate(
                    kind: .dotsAndBoxes,
                    difficulty: difficulty,
                    paperWidth: width,
                    seed: seed,
                    language: language
                )
                XCTAssertEqual(sheetA, sheetB)
                XCTAssertEqual(sheetA.kind, .dotsAndBoxes)

                assertLinesFit(sheetA.puzzleLines, paperWidth: width, context: "dotsAndBoxes \(language) \(width) \(difficulty)")
                assertLinesFit(sheetA.hintLines, paperWidth: width, context: "dotsAndBoxes hints \(language) \(width) \(difficulty)")
                assertLinesFit(sheetA.solutionLines, paperWidth: width, context: "dotsAndBoxes solution \(language) \(width) \(difficulty)")

                let dotRows = sheetA.puzzleLines.filter { $0.contains("o") && !$0.contains("|") }
                XCTAssertEqual(dotRows.count, boxRows + 1)
                for row in dotRows {
                    XCTAssertEqual(row.filter { $0 == "o" }.count, boxCols + 1)
                }

                let joinedPuzzle = sheetA.puzzleLines.joined(separator: "\n")
                XCTAssertTrue(joinedPuzzle.contains(p1Token))
                XCTAssertTrue(joinedPuzzle.contains(p2Token))

                let hintsText = sheetA.hintLines.joined(separator: " ")
                XCTAssertTrue(hintsText.contains("\(boxCols * boxRows)"))
            }
        }
    }

    // MARK: - Tic-Tac-Toe 6-Pack

    func testTicTacToeSixPackWidthsAndLocalizedLabels() {
        let seed: UInt64 = 0x71C_7AC_70E
        for language in AppLanguage.allCases {
            let matchWord: String
            let drawLabel: String
            switch language {
            case .english: (matchWord, drawLabel) = ("GAME", "DRAW")
            case .german: (matchWord, drawLabel) = ("SPIEL", "REMIS")
            case .russian: (matchWord, drawLabel) = ("ИГРА", "НИЧЬЯ")
            }

            for width in PaperWidth.allCases {
                for difficulty in PuzzleDifficulty.allCases {
                    let sheet = ThermalPuzzleEngine.generate(
                        kind: .ticTacToe,
                        difficulty: difficulty,
                        paperWidth: width,
                        seed: seed,
                        language: language
                    )
                    XCTAssertEqual(sheet.kind, .ticTacToe)

                    assertLinesFit(sheet.puzzleLines, paperWidth: width, context: "ticTacToe \(language) \(width) \(difficulty)")
                    assertLinesFit(sheet.hintLines, paperWidth: width, context: "ticTacToe hints \(language) \(width) \(difficulty)")
                    assertLinesFit(sheet.solutionLines, paperWidth: width, context: "ticTacToe solution \(language) \(width) \(difficulty)")

                    let joined = sheet.puzzleLines.joined(separator: "\n")
                    for gameNumber in 1...6 {
                        XCTAssertTrue(
                            joined.contains("\(matchWord) \(gameNumber)"),
                            "Missing '\(matchWord) \(gameNumber)' for \(language) \(width)"
                        )
                    }
                    XCTAssertEqual(countOccurrences(of: "[ ]X [ ]O [ ]=", in: joined), 6)
                    XCTAssertTrue(joined.contains(drawLabel), "Missing tally draw label '\(drawLabel)'")

                    let solutionText = sheet.solutionLines.joined(separator: " ")
                    XCTAssertTrue(solutionText.contains("1-2-3"))
                    XCTAssertTrue(solutionText.contains("1-5-9"))
                    XCTAssertTrue(solutionText.contains("3-5-7"))
                }
            }
        }
    }

    // MARK: - Cryptogram

    func testCryptogramZeroFixedPointsCluesAndSolutionKey() {
        let expectedClues: [(PuzzleDifficulty, Int)] = [
            (.easy, 4),
            (.medium, 2),
            (.hard, 0)
        ]

        for language in AppLanguage.allCases {
            let cluePrefix: String
            let answerHeader: String
            switch language {
            case .english:
                cluePrefix = "Clues: "
                answerHeader = "ANSWER KEY"
            case .german:
                cluePrefix = "Tipps: "
                answerHeader = "LÖSUNG"
            case .russian:
                cluePrefix = "Подск.: "
                answerHeader = "ОТВЕТЫ"
            }

            for seedOffset in UInt64(1)...UInt64(15) {
                let seed = 0xC219_7000 &+ seedOffset &* 7919
                for width in PaperWidth.allCases {
                    let puzzleA = ThermalPuzzleEngine.generate(
                        kind: .cryptogram,
                        difficulty: .medium,
                        paperWidth: width,
                        seed: seed,
                        language: language
                    )
                    let puzzleB = ThermalPuzzleEngine.generate(
                        kind: .cryptogram,
                        difficulty: .medium,
                        paperWidth: width,
                        seed: seed,
                        language: language
                    )
                    XCTAssertEqual(puzzleA, puzzleB)
                    XCTAssertEqual(puzzleA.kind, .cryptogram)

                    assertLinesFit(puzzleA.puzzleLines, paperWidth: width, context: "cryptogram \(language) \(width) seed \(seed)")
                    assertLinesFit(puzzleA.hintLines, paperWidth: width, context: "cryptogram hints \(language) \(width) seed \(seed)")
                    assertLinesFit(puzzleA.solutionLines, paperWidth: width, context: "cryptogram solution \(language) \(width) seed \(seed)")

                    // Verify write-in underscore line precedes every cipher line.
                    let cipherLines = extractCipherLines(from: puzzleA.puzzleLines)
                    XCTAssertFalse(cipherLines.isEmpty)
                    XCTAssertTrue(puzzleA.puzzleLines.contains(where: { $0.contains("_") }))

                    // Verify derangement: zero fixed points + bijective key + exact decryption.
                    let keyPairs = parseCryptogramKey(from: puzzleA.solutionLines, language: language)
                    XCTAssertFalse(keyPairs.isEmpty, "Failed to parse cryptogram key for \(language)")

                    var decodeMap: [Character: Character] = [:]
                    var plainSet = Set<Character>()
                    for (cipher, plain) in keyPairs {
                        XCTAssertNotEqual(
                            cipher,
                            plain,
                            "Fixed point '\(cipher)=\(plain)' found in \(language) seed \(seed)"
                        )
                        XCTAssertNil(decodeMap[cipher], "Duplicate cipher key '\(cipher)'")
                        XCTAssertTrue(plainSet.insert(plain).inserted, "Duplicate plain target '\(plain)'")
                        decodeMap[cipher] = plain
                    }

                    let decryptedQuote = cipherLines
                        .joined(separator: " ")
                        .map { decodeMap[$0] ?? $0 }
                    let decryptedNormalized = String(decryptedQuote)
                    let solutionQuote = puzzleA.solutionLines
                        .prefix(while: { !$0.hasPrefix("- ") })
                        .joined(separator: " ")
                    XCTAssertEqual(decryptedNormalized, solutionQuote, "Key did not decode cipher to plaintext in \(language)")
                }
            }

            // Verify clue counts per difficulty.
            let clueSeed: UInt64 = 0xC219_CAFE
            for (difficulty, expectedCount) in expectedClues {
                let crypto = ThermalPuzzleEngine.generate(
                    kind: .cryptogram,
                    difficulty: difficulty,
                    paperWidth: .mm80,
                    seed: clueSeed,
                    language: language
                )
                let keySet = Set(parseCryptogramKey(from: crypto.solutionLines, language: language).map { "\($0.0)=\($0.1)" })
                if expectedCount == 0 {
                    XCTAssertFalse(crypto.hintLines.contains(where: { $0.hasPrefix(cluePrefix) }))
                } else {
                    let clueJoined = crypto.hintLines.joined(separator: " ")
                    XCTAssertTrue(clueJoined.contains(cluePrefix), "Expected clue prefix '\(cluePrefix)' for \(difficulty) \(language)")
                    let foundClues = clueJoined
                        .split(whereSeparator: { $0.isWhitespace })
                        .map(String.init)
                        .filter { keySet.contains($0) }
                    XCTAssertEqual(foundClues.count, expectedCount, "Wrong starter clue count for \(difficulty) \(language)")
                }
            }

            // Verify ESC/POS encoding for answer key toggle & localized code page.
            let sample = ThermalPuzzleEngine.generate(
                kind: .cryptogram,
                difficulty: .easy,
                paperWidth: .mm80,
                seed: clueSeed,
                language: language
            )
            let utf8Bytes = Array(ThermalPuzzleEngine.buildESCPOS(
                puzzle: sample,
                includeSolution: true,
                settings: makeSettings(paperWidth: .mm80, autoCut: true, codePage: .utf8, language: language)
            ))
            XCTAssertTrue(utf8Bytes.starts(with: [0x1B, 0x40]))
            XCTAssertTrue(containsByteSequence(utf8Bytes, [0x1D, 0x56, 0x42, 0x00]))
            XCTAssertTrue(containsByteSequence(utf8Bytes, Array(answerHeader.utf8)))

            let noKeyBytes = Array(ThermalPuzzleEngine.buildESCPOS(
                puzzle: sample,
                includeSolution: false,
                settings: makeSettings(paperWidth: .mm80, autoCut: false, codePage: codePage(for: language), language: language)
            ))
            XCTAssertTrue(noKeyBytes.starts(with: [0x1B, 0x40]))
            XCTAssertFalse(containsByteSequence(noKeyBytes, [0x1D, 0x56]))
            XCTAssertFalse(containsByteSequence(noKeyBytes, Array(answerHeader.utf8)))
        }
    }

    // MARK: - Trivia Cards

    func testTriviaCardsCoverageShuffleBoundsAndFoldESCPOS() {
        for language in AppLanguage.allCases {
            var uniqueQuestions = Set<String>()
            var observedCorrectIndices = Set<Int>()

            for seed in UInt64(1)...UInt64(250) {
                let cardA = ThermalCalendarEngine.generateTrivia(seed: seed, language: language)
                let cardB = ThermalCalendarEngine.generateTrivia(seed: seed, language: language)
                XCTAssertEqual(cardA, cardB, "Trivia seed \(seed) not deterministic for \(language)")
                XCTAssertEqual(cardA.seed, seed)
                XCTAssertEqual(cardA.options.count, 4)
                XCTAssertTrue(cardA.options.indices.contains(cardA.correctIndex))
                XCTAssertFalse(cardA.question.isEmpty)
                XCTAssertFalse(cardA.category.isEmpty)

                uniqueQuestions.insert(cardA.question)
                observedCorrectIndices.insert(cardA.correctIndex)
            }

            XCTAssertGreaterThanOrEqual(uniqueQuestions.count, 18, "Expected 18 unique trivia questions for \(language)")
            XCTAssertEqual(
                observedCorrectIndices,
                Set(0..<4),
                "Expected shuffled trivia correctIndex to span all 4 positions in \(language), got \(observedCorrectIndices)"
            )

            let foldMarker: String
            let answerLabel: String
            switch language {
            case .english: (foldMarker, answerLabel) = ("FOLD HERE", "ANSWER")
            case .german: (foldMarker, answerLabel) = ("HIER FALTEN", "ANTWORT")
            case .russian: (foldMarker, answerLabel) = ("СОГНУТЬ ЗДЕСЬ", "ОТВЕТ")
            }

            let sample = ThermalCalendarEngine.generateTrivia(seed: 42, language: language)
            for width in PaperWidth.allCases {
                let linesWithFold = ThermalCalendarEngine.formatTriviaLines(
                    card: sample,
                    includeAnswerFold: true,
                    paperWidth: width,
                    language: language
                )
                assertLinesFit(linesWithFold, paperWidth: width, context: "trivia fold \(language) \(width)")
                XCTAssertTrue(linesWithFold.joined(separator: "\n").contains(foldMarker))
                XCTAssertTrue(linesWithFold.joined(separator: "\n").contains(answerLabel))

                let linesWithoutFold = ThermalCalendarEngine.formatTriviaLines(
                    card: sample,
                    includeAnswerFold: false,
                    paperWidth: width,
                    language: language
                )
                assertLinesFit(linesWithoutFold, paperWidth: width, context: "trivia no-fold \(language) \(width)")
                XCTAssertFalse(linesWithoutFold.joined(separator: "\n").contains(foldMarker))
            }

            let escposWithFold = Array(ThermalCalendarEngine.buildTriviaESCPOS(
                card: sample,
                includeAnswerFold: true,
                settings: makeSettings(paperWidth: .mm80, autoCut: true, codePage: .utf8, language: language)
            ))
            XCTAssertTrue(escposWithFold.starts(with: [0x1B, 0x40]))
            XCTAssertTrue(containsByteSequence(escposWithFold, [0x1D, 0x56, 0x42, 0x00]))
            XCTAssertTrue(containsByteSequence(escposWithFold, Array(foldMarker.utf8)))
            XCTAssertTrue(containsByteSequence(escposWithFold, Array(answerLabel.utf8)))

            let escposWithoutFold = Array(ThermalCalendarEngine.buildTriviaESCPOS(
                card: sample,
                includeAnswerFold: false,
                settings: makeSettings(paperWidth: .mm58, autoCut: false, codePage: .utf8, language: language)
            ))
            XCTAssertTrue(escposWithoutFold.starts(with: [0x1B, 0x40]))
            XCTAssertFalse(containsByteSequence(escposWithoutFold, [0x1D, 0x56]))
            XCTAssertFalse(containsByteSequence(escposWithoutFold, Array(foldMarker.utf8)))
        }
    }

    // MARK: - Would You Rather Prompts

    func testWouldYouRatherCoverageWidthsAndCheckboxesESCPOS() {
        for language in AppLanguage.allCases {
            var uniquePrompts = Set<String>()
            for seed in UInt64(1)...UInt64(250) {
                let promptA = ThermalCalendarEngine.generateWouldYouRather(seed: seed, language: language)
                let promptB = ThermalCalendarEngine.generateWouldYouRather(seed: seed, language: language)
                XCTAssertEqual(promptA, promptB)
                XCTAssertEqual(promptA.seed, seed)
                XCTAssertFalse(promptA.optionA.isEmpty)
                XCTAssertFalse(promptA.optionB.isEmpty)
                XCTAssertFalse(promptA.category.isEmpty)
                uniquePrompts.insert("\(promptA.optionA)|\(promptA.optionB)")
            }
            XCTAssertGreaterThanOrEqual(uniquePrompts.count, 18, "Expected 18 unique prompts for \(language)")

            let orDivider: String
            switch language {
            case .english: orDivider = "-- OR --"
            case .german: orDivider = "-- ODER --"
            case .russian: orDivider = "-- ИЛИ --"
            }

            let sample = ThermalCalendarEngine.generateWouldYouRather(seed: 77, language: language)
            for width in PaperWidth.allCases {
                let lines = ThermalCalendarEngine.formatWouldYouRatherLines(
                    prompt: sample,
                    paperWidth: width,
                    language: language
                )
                assertLinesFit(lines, paperWidth: width, context: "wouldYouRather \(language) \(width)")
                let text = lines.joined(separator: "\n")
                XCTAssertTrue(text.contains("[ ] A)"))
                XCTAssertTrue(text.contains("[ ] B)"))
                XCTAssertTrue(text.contains(orDivider))
            }

            let escposCut = Array(ThermalCalendarEngine.buildWouldYouRatherESCPOS(
                prompt: sample,
                settings: makeSettings(paperWidth: .mm80, autoCut: true, codePage: .utf8, language: language)
            ))
            XCTAssertTrue(escposCut.starts(with: [0x1B, 0x40]))
            XCTAssertTrue(containsByteSequence(escposCut, [0x1D, 0x56, 0x42, 0x00]))
            XCTAssertTrue(containsByteSequence(escposCut, Array("[ ] A)".utf8)))
            XCTAssertTrue(containsByteSequence(escposCut, Array("[ ] B)".utf8)))
            XCTAssertTrue(containsByteSequence(escposCut, Array(orDivider.utf8)))

            let escposNoCut = Array(ThermalCalendarEngine.buildWouldYouRatherESCPOS(
                prompt: sample,
                settings: makeSettings(paperWidth: .mm58, autoCut: false, codePage: .utf8, language: language)
            ))
            XCTAssertTrue(escposNoCut.starts(with: [0x1B, 0x40]))
            XCTAssertFalse(containsByteSequence(escposNoCut, [0x1D, 0x56]))
        }
    }

    // MARK: - Currency Symbol & CalendarFunKind Metadata

    func testCurrencySymbolAndCalendarFunKindMetadata() {
        XCTAssertEqual(ThermalCalendarEngine.currencySymbol(for: .english), "$")
        XCTAssertEqual(ThermalCalendarEngine.currencySymbol(for: .german), "€")
        XCTAssertEqual(ThermalCalendarEngine.currencySymbol(for: .russian), "руб.")

        XCTAssertEqual(CalendarFunKind.allCases.count, 6)
        for kind in CalendarFunKind.allCases {
            XCTAssertFalse(kind.systemImage.isEmpty)
            for language in AppLanguage.allCases {
                XCTAssertFalse(kind.displayName(for: language).isEmpty)
            }
        }
    }
}
