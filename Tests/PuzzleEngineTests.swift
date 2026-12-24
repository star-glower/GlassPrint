import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class PuzzleEngineTests: XCTestCase {

    // MARK: - Helpers

    private func makeSettings(
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial,
        codePage: ESCPOSCodePage = .cp437
    ) -> PrinterSettings {
        var settings = PrinterSettings.default
        settings.paperWidth = paperWidth
        settings.autoCut = autoCut
        settings.cutMode = cutMode
        settings.codePage = codePage
        return settings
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

    /// Parses a Sudoku ASCII grid into rows of digits (with `0` for blank cells).
    /// Supports both single-cell pipe layouts (9x9 on 80mm, space blanks) and
    /// grouped-box pipe layouts (4x4 and 9x9 on 58mm, `.` blanks).
    private func parseSudokuGrid(
        from lines: [String],
        dimension: Int
    ) -> [[Int]]? {
        var rows: [[Int]] = []
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Skip horizontal border lines (e.g. "+-----+-----+", "+===+===+...").
            if trimmed.isEmpty || trimmed.allSatisfy({ $0 == "+" || $0 == "-" || $0 == "=" || $0 == " " }) {
                continue
            }
            guard trimmed.hasPrefix("|"), trimmed.hasSuffix("|") else {
                continue
            }
            let segments = trimmed.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false)
            var cells: [Int] = []

            if segments.count == dimension {
                // One cell per pipe segment (e.g. 9x9 on 80mm: "| 1 |   | 3 | ... |").
                for segment in segments {
                    let cell = segment.trimmingCharacters(in: .whitespaces)
                    if cell.isEmpty || cell == "." || cell == "_" {
                        cells.append(0)
                    } else if cell.count == 1, let digit = cell.first?.wholeNumberValue, (1...dimension).contains(digit) {
                        cells.append(digit)
                    }
                }
            } else {
                // Grouped box segments (e.g. 4x4 or 9x9 on 58mm: "| 1 . | . 4 |").
                for segment in segments {
                    for token in segment.split(whereSeparator: { $0.isWhitespace }) {
                        if token.count == 1, let ch = token.first {
                            if let digit = ch.wholeNumberValue, (1...dimension).contains(digit) {
                                cells.append(digit)
                            } else if ch == "." || ch == "_" || ch == "?" {
                                cells.append(0)
                            }
                        }
                    }
                }
            }

            if cells.count == dimension {
                rows.append(cells)
            }
        }
        return rows.count == dimension ? rows : nil
    }

    private func assertValidSudokuSolution(
        _ grid: [[Int]],
        dimension: Int,
        boxSize: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let expected = Set(1...dimension)
        XCTAssertEqual(grid.count, dimension, "Expected \(dimension) rows", file: file, line: line)

        for r in 0..<dimension {
            XCTAssertEqual(grid[r].count, dimension, "Row \(r) wrong width", file: file, line: line)
            XCTAssertFalse(grid[r].contains(0), "Row \(r) contains blank cell", file: file, line: line)
            XCTAssertEqual(Set(grid[r]), expected, "Row \(r) invalid: \(grid[r])", file: file, line: line)
        }

        for c in 0..<dimension {
            let column = (0..<dimension).map { grid[$0][c] }
            XCTAssertEqual(Set(column), expected, "Column \(c) invalid: \(column)", file: file, line: line)
        }

        for boxRow in stride(from: 0, to: dimension, by: boxSize) {
            for boxCol in stride(from: 0, to: dimension, by: boxSize) {
                var boxValues: [Int] = []
                for r in boxRow..<(boxRow + boxSize) {
                    for c in boxCol..<(boxCol + boxSize) {
                        boxValues.append(grid[r][c])
                    }
                }
                XCTAssertEqual(
                    Set(boxValues),
                    expected,
                    "Box (\(boxRow),\(boxCol)) invalid: \(boxValues)",
                    file: file,
                    line: line
                )
            }
        }
    }

    private func assertPuzzleMatchesSolution(
        puzzle: [[Int]],
        solution: [[Int]],
        dimension: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for r in 0..<dimension {
            for c in 0..<dimension {
                if puzzle[r][c] != 0 {
                    XCTAssertEqual(
                        puzzle[r][c],
                        solution[r][c],
                        "Given clue at (\(r),\(c)) does not match solution",
                        file: file,
                        line: line
                    )
                }
            }
        }
    }

    private func countBlanks(in grid: [[Int]]) -> Int {
        grid.reduce(0) { sum, row in
            sum + row.filter { $0 == 0 }.count
        }
    }

    private func extractLetterGrid(from lines: [String]) -> [[Character]] {
        let candidateRows = lines.compactMap { line -> [Character]? in
            let letters = line.uppercased().filter { $0.isASCII && $0.isLetter }
            return letters.count >= 8 ? Array(letters) : nil
        }
        let grouped = Dictionary(grouping: candidateRows, by: { $0.count })
        guard let best = grouped.max(by: { $0.value.count < $1.value.count })?.value else {
            return []
        }
        return best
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

    private func mazeHasConnectedSolutionPath(in lines: [String]) -> Bool {
        let grid = lines.map { Array($0) }
        guard !grid.isEmpty else { return false }
        var start: (Int, Int)?
        var end: (Int, Int)?
        for r in 0..<grid.count {
            for c in 0..<grid[r].count {
                if grid[r][c] == "S" { start = (r, c) }
                if grid[r][c] == "E" { end = (r, c) }
            }
        }
        guard let s = start, let e = end else { return false }
        let walkables: Set<Character> = ["S", "E", "*"]
        var visited: Set<Int> = [s.0 * 1000 + s.1]
        var queue: [(Int, Int)] = [s]
        var head = 0
        let dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)]
        while head < queue.count {
            let (r, c) = queue[head]
            head += 1
            if r == e.0 && c == e.1 { return true }
            for (dr, dc) in dirs {
                let nr = r + dr
                let nc = c + dc
                guard nr >= 0, nr < grid.count, nc >= 0, nc < grid[nr].count else { continue }
                guard walkables.contains(grid[nr][nc]) else { continue }
                let key = nr * 1000 + nc
                if visited.insert(key).inserted {
                    queue.append((nr, nc))
                }
            }
        }
        return false
    }

    // MARK: - Enum Metadata

    func testEnumMetadataIsPopulated() {
        XCTAssertEqual(PuzzleKind.allCases.count, 4)
        for kind in PuzzleKind.allCases {
            XCTAssertEqual(kind.id, kind.rawValue)
            XCTAssertFalse(kind.displayName.isEmpty)
            XCTAssertFalse(kind.systemImage.isEmpty)
        }

        XCTAssertEqual(PuzzleDifficulty.allCases, [.easy, .medium, .hard])
        for diff in PuzzleDifficulty.allCases {
            XCTAssertEqual(diff.id, diff.rawValue)
            XCTAssertFalse(diff.displayName.isEmpty)
        }

        XCTAssertEqual(WordSearchTheme.allCases.count, 5)
        for theme in WordSearchTheme.allCases {
            XCTAssertEqual(theme.id, theme.rawValue)
            XCTAssertFalse(theme.displayName.isEmpty)
            XCTAssertFalse(theme.words.isEmpty)
        }
    }

    // MARK: - Sudoku 4x4

    func testSudoku4x4ValidityAndPaperFit() throws {
        let seed: UInt64 = 0x4444_2026_0001

        for width in PaperWidth.allCases {
            let generated = ThermalPuzzleEngine.generate(
                kind: .sudoku4x4,
                difficulty: .medium,
                paperWidth: width,
                seed: seed
            )

            XCTAssertEqual(generated.kind, .sudoku4x4)
            XCTAssertEqual(generated.seed, seed)
            XCTAssertFalse(generated.title.isEmpty)
            XCTAssertFalse(generated.subtitle.isEmpty)

            assertLinesFit(generated.puzzleLines, paperWidth: width, context: "sudoku4x4 puzzle \(width)")
            assertLinesFit(generated.solutionLines, paperWidth: width, context: "sudoku4x4 solution \(width)")

            let puzzleGrid = try XCTUnwrap(parseSudokuGrid(from: generated.puzzleLines, dimension: 4))
            let solutionGrid = try XCTUnwrap(parseSudokuGrid(from: generated.solutionLines, dimension: 4))

            for line in generated.solutionLines {
                XCTAssertFalse(line.contains("."), "Solution line must not contain '.' placeholder: '\(line)'")
                XCTAssertFalse(line.contains("_"), "Solution line must not contain '_' placeholder: '\(line)'")
            }

            assertValidSudokuSolution(solutionGrid, dimension: 4, boxSize: 2)
            assertPuzzleMatchesSolution(puzzle: puzzleGrid, solution: solutionGrid, dimension: 4)
        }
    }

    func testSudoku4x4DeterminismAndDifficultyBlanks() throws {
        let seed: UInt64 = 42_004

        let easyA = ThermalPuzzleEngine.generate(kind: .sudoku4x4, difficulty: .easy, paperWidth: .mm80, seed: seed)
        let easyB = ThermalPuzzleEngine.generate(kind: .sudoku4x4, difficulty: .easy, paperWidth: .mm80, seed: seed)
        XCTAssertEqual(easyA, easyB)

        let medium = ThermalPuzzleEngine.generate(kind: .sudoku4x4, difficulty: .medium, paperWidth: .mm80, seed: seed)
        let hard = ThermalPuzzleEngine.generate(kind: .sudoku4x4, difficulty: .hard, paperWidth: .mm80, seed: seed)

        let easyBlanks = countBlanks(in: try XCTUnwrap(parseSudokuGrid(from: easyA.puzzleLines, dimension: 4)))
        let mediumBlanks = countBlanks(in: try XCTUnwrap(parseSudokuGrid(from: medium.puzzleLines, dimension: 4)))
        let hardBlanks = countBlanks(in: try XCTUnwrap(parseSudokuGrid(from: hard.puzzleLines, dimension: 4)))

        XCTAssertLessThan(easyBlanks, mediumBlanks, "Expected easy blanks (\(easyBlanks)) < medium (\(mediumBlanks))")
        XCTAssertLessThan(mediumBlanks, hardBlanks, "Expected medium blanks (\(mediumBlanks)) < hard (\(hardBlanks))")
        XCTAssertGreaterThan(easyBlanks, 0)
        XCTAssertLessThan(hardBlanks, 16)

        assertValidSudokuSolution(try XCTUnwrap(parseSudokuGrid(from: easyA.solutionLines, dimension: 4)), dimension: 4, boxSize: 2)
        assertValidSudokuSolution(try XCTUnwrap(parseSudokuGrid(from: hard.solutionLines, dimension: 4)), dimension: 4, boxSize: 2)
    }

    // MARK: - Sudoku 9x9

    func testSudoku9x9ValidityAndPaperFit() throws {
        let seed: UInt64 = 0x9999_2026_0007

        for width in PaperWidth.allCases {
            let generated = ThermalPuzzleEngine.generate(
                kind: .sudoku9x9,
                difficulty: .medium,
                paperWidth: width,
                seed: seed
            )

            XCTAssertEqual(generated.kind, .sudoku9x9)
            XCTAssertEqual(generated.seed, seed)

            assertLinesFit(generated.puzzleLines, paperWidth: width, context: "sudoku9x9 puzzle \(width)")
            assertLinesFit(generated.solutionLines, paperWidth: width, context: "sudoku9x9 solution \(width)")

            let puzzleGrid = try XCTUnwrap(parseSudokuGrid(from: generated.puzzleLines, dimension: 9))
            let solutionGrid = try XCTUnwrap(parseSudokuGrid(from: generated.solutionLines, dimension: 9))

            for line in generated.solutionLines {
                XCTAssertFalse(line.contains("."), "Solution line must not contain '.' placeholder: '\(line)'")
                XCTAssertFalse(line.contains("_"), "Solution line must not contain '_' placeholder: '\(line)'")
            }

            assertValidSudokuSolution(solutionGrid, dimension: 9, boxSize: 3)
            assertPuzzleMatchesSolution(puzzle: puzzleGrid, solution: solutionGrid, dimension: 9)
        }
    }

    func testSudoku9x9DeterminismAndDifficultyBlanks() throws {
        let seed: UInt64 = 900_009

        let easyA = ThermalPuzzleEngine.generate(kind: .sudoku9x9, difficulty: .easy, paperWidth: .mm80, seed: seed)
        let easyB = ThermalPuzzleEngine.generate(kind: .sudoku9x9, difficulty: .easy, paperWidth: .mm80, seed: seed)
        XCTAssertEqual(easyA, easyB)

        let medium = ThermalPuzzleEngine.generate(kind: .sudoku9x9, difficulty: .medium, paperWidth: .mm80, seed: seed)
        let hard = ThermalPuzzleEngine.generate(kind: .sudoku9x9, difficulty: .hard, paperWidth: .mm80, seed: seed)

        let easyBlanks = countBlanks(in: try XCTUnwrap(parseSudokuGrid(from: easyA.puzzleLines, dimension: 9)))
        let mediumBlanks = countBlanks(in: try XCTUnwrap(parseSudokuGrid(from: medium.puzzleLines, dimension: 9)))
        let hardBlanks = countBlanks(in: try XCTUnwrap(parseSudokuGrid(from: hard.puzzleLines, dimension: 9)))

        XCTAssertLessThan(easyBlanks, mediumBlanks)
        XCTAssertLessThan(mediumBlanks, hardBlanks)
        XCTAssertGreaterThan(easyBlanks, 0)
        XCTAssertLessThan(hardBlanks, 81)

        assertValidSudokuSolution(try XCTUnwrap(parseSudokuGrid(from: easyA.solutionLines, dimension: 9)), dimension: 9, boxSize: 3)
        assertValidSudokuSolution(try XCTUnwrap(parseSudokuGrid(from: hard.solutionLines, dimension: 9)), dimension: 9, boxSize: 3)
    }

    // MARK: - Maze

    func testMazeDeterminismEndpointsFitAndSolutionPath() {
        let seed: UInt64 = 0x1A2E_2026_0011

        for width in PaperWidth.allCases {
            let mazeA = ThermalPuzzleEngine.generate(
                kind: .maze,
                difficulty: .medium,
                paperWidth: width,
                seed: seed
            )
            let mazeB = ThermalPuzzleEngine.generate(
                kind: .maze,
                difficulty: .medium,
                paperWidth: width,
                seed: seed
            )
            let mazeOther = ThermalPuzzleEngine.generate(
                kind: .maze,
                difficulty: .medium,
                paperWidth: width,
                seed: seed &+ 12345
            )

            XCTAssertEqual(mazeA, mazeB, "Same seed must produce identical maze output")
            XCTAssertNotEqual(mazeA.puzzleLines, mazeOther.puzzleLines, "Different seeds should produce different mazes")

            assertLinesFit(mazeA.puzzleLines, paperWidth: width, context: "maze puzzle \(width)")
            assertLinesFit(mazeA.solutionLines, paperWidth: width, context: "maze solution \(width)")

            let puzzleText = mazeA.puzzleLines.joined(separator: "\n")
            let solutionText = mazeA.solutionLines.joined(separator: "\n")

            XCTAssertTrue(puzzleText.contains("S"), "Maze puzzle missing start marker 'S'")
            XCTAssertTrue(puzzleText.contains("E"), "Maze puzzle missing end marker 'E'")
            XCTAssertTrue(solutionText.contains("S"), "Maze solution missing start marker 'S'")
            XCTAssertTrue(solutionText.contains("E"), "Maze solution missing end marker 'E'")

            XCTAssertNotEqual(mazeA.puzzleLines, mazeA.solutionLines, "Solution must mark a path")
            let puzzlePathCount = puzzleText.filter { $0 == "." || $0 == "*" }.count
            let solutionPathCount = solutionText.filter { $0 == "." || $0 == "*" }.count
            XCTAssertGreaterThan(
                solutionPathCount,
                puzzlePathCount,
                "Expected solution to contain path markers ('.' or '*') beyond unsolved maze"
            )
            XCTAssertTrue(
                mazeHasConnectedSolutionPath(in: mazeA.solutionLines),
                "Expected continuous '*' path connecting S to E for \(width)"
            )
        }
    }

    // MARK: - Word Search

    func testWordSearchThemedWordsFitAndHintBank() {
        let seed: UInt64 = 0xC0FF_EE20_2601

        for width in PaperWidth.allCases {
            let puzzleA = ThermalPuzzleEngine.generate(
                kind: .wordSearch,
                difficulty: .medium,
                theme: .coffee,
                paperWidth: width,
                seed: seed
            )
            let puzzleB = ThermalPuzzleEngine.generate(
                kind: .wordSearch,
                difficulty: .medium,
                theme: .coffee,
                paperWidth: width,
                seed: seed
            )

            XCTAssertEqual(puzzleA, puzzleB)
            assertLinesFit(puzzleA.puzzleLines, paperWidth: width, context: "wordSearch puzzle \(width)")
            assertLinesFit(puzzleA.hintLines, paperWidth: width, context: "wordSearch hints \(width)")
            assertLinesFit(puzzleA.solutionLines, paperWidth: width, context: "wordSearch solution \(width)")

            let hintBankText = puzzleA.hintLines.dropFirst().joined(separator: " ")
            let themeWords = WordSearchTheme.coffee.words.map {
                String($0.uppercased().filter { $0.isASCII && $0.isLetter })
            }.filter { !$0.isEmpty }

            let foundInHints = themeWords.filter { hintBankText.contains($0) }
            XCTAssertFalse(foundInHints.isEmpty, "Expected hint bank to contain themed coffee words: \(hintBankText)")

            let letterGrid = extractLetterGrid(from: puzzleA.puzzleLines)
            let expectedGridSize = (width == .mm80) ? 12 : 10
            XCTAssertEqual(letterGrid.count, expectedGridSize, "Unexpected word search row count for \(width)")
            XCTAssertEqual(letterGrid.first?.count, expectedGridSize, "Unexpected word search column count for \(width)")

            for word in foundInHints {
                XCTAssertTrue(
                    gridContainsWord(word, in: letterGrid),
                    "Hint word '\(word)' not found in word search grid for \(width)"
                )
            }

            XCTAssertNotEqual(puzzleA.puzzleLines, puzzleA.solutionLines)
        }
    }

    func testWordSearchCustomWordsSanitizedUppercase() {
        let seed: UInt64 = 0x5EED_0042_CAFE
        let rawCustom = ["swift!", "glass-99", "esc_pos", "  print "]
        let expectedSanitized = ["SWIFT", "GLASS", "ESCPOS", "PRINT"]

        for width in PaperWidth.allCases {
            let generated = ThermalPuzzleEngine.generate(
                kind: .wordSearch,
                difficulty: .easy,
                theme: .tech,
                customWords: rawCustom,
                paperWidth: width,
                seed: seed
            )

            assertLinesFit(generated.puzzleLines, paperWidth: width, context: "custom wordSearch puzzle \(width)")
            assertLinesFit(generated.hintLines, paperWidth: width, context: "custom wordSearch hints \(width)")
            assertLinesFit(generated.solutionLines, paperWidth: width, context: "custom wordSearch solution \(width)")

            let hintBankText = generated.hintLines.dropFirst().joined(separator: " ")
            XCTAssertEqual(hintBankText, hintBankText.uppercased(), "Hint bank words should be uppercase")
            for punctuation in ["!", "-", "_", "9"] {
                XCTAssertFalse(hintBankText.contains(punctuation), "Hint bank should sanitize '\(punctuation)': \(hintBankText)")
            }

            let found = expectedSanitized.filter { hintBankText.contains($0) }
            XCTAssertEqual(
                found.count,
                expectedSanitized.count,
                "Expected all sanitized custom words in hints (\(expectedSanitized)), got: \(hintBankText)"
            )

            let letterGrid = extractLetterGrid(from: generated.puzzleLines)
            for word in found {
                XCTAssertTrue(
                    gridContainsWord(word, in: letterGrid),
                    "Custom word '\(word)' not found in word search grid for \(width)"
                )
            }
        }
    }

    // MARK: - ESC/POS Builder

    func testBuildESCPOSInitCutAndAnswerKey() {
        let puzzle = ThermalPuzzleEngine.generate(
            kind: .sudoku4x4,
            difficulty: .medium,
            paperWidth: .mm80,
            seed: 123_456
        )
        let answerKeyBytes = Array("ANSWER KEY".utf8)
        let partialCutBytes: [UInt8] = [0x1D, 0x56, 0x42, 0x00]
        let fullCutBytes: [UInt8] = [0x1D, 0x56, 0x41, 0x00]

        let withSolutionAndCut = Array(ThermalPuzzleEngine.buildESCPOS(
            puzzle: puzzle,
            includeSolution: true,
            settings: makeSettings(paperWidth: .mm80, autoCut: true, cutMode: .partial)
        ))
        XCTAssertTrue(withSolutionAndCut.starts(with: [0x1B, 0x40]), "Must start with ESC @")
        XCTAssertTrue(containsByteSequence(withSolutionAndCut, partialCutBytes), "Expected GS V partial cut")
        XCTAssertTrue(containsByteSequence(withSolutionAndCut, answerKeyBytes), "Expected ANSWER KEY when includeSolution == true")

        let withoutSolutionNoCut = Array(ThermalPuzzleEngine.buildESCPOS(
            puzzle: puzzle,
            includeSolution: false,
            settings: makeSettings(paperWidth: .mm58, autoCut: false, cutMode: .partial)
        ))
        XCTAssertTrue(withoutSolutionNoCut.starts(with: [0x1B, 0x40]), "Must start with ESC @")
        XCTAssertFalse(containsByteSequence(withoutSolutionNoCut, [0x1D, 0x56]), "Must not emit GS V when autoCut == false")
        XCTAssertFalse(containsByteSequence(withoutSolutionNoCut, answerKeyBytes), "Must not include ANSWER KEY when includeSolution == false")

        let withFullCut = Array(ThermalPuzzleEngine.buildESCPOS(
            puzzle: puzzle,
            includeSolution: false,
            settings: makeSettings(paperWidth: .mm80, autoCut: true, cutMode: .full)
        ))
        XCTAssertTrue(withFullCut.starts(with: [0x1B, 0x40]))
        XCTAssertTrue(containsByteSequence(withFullCut, fullCutBytes), "Expected GS V full cut")
    }
}
