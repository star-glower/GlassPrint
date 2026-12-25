import Foundation

/// Printable thermal puzzle categories supported by ``ThermalPuzzleEngine``.
public enum PuzzleKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case sudoku4x4
    case sudoku9x9
    case maze
    case wordSearch
    case battleship
    case dotsAndBoxes
    case ticTacToe
    case cryptogram

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.sudoku4x4, .english), (.sudoku4x4, .german): "Sudoku 4×4"
        case (.sudoku4x4, .russian): "Судоку 4×4"
        case (.sudoku9x9, .english), (.sudoku9x9, .german): "Sudoku 9×9"
        case (.sudoku9x9, .russian): "Судоку 9×9"
        case (.maze, .english): "Maze"
        case (.maze, .german): "Labyrinth"
        case (.maze, .russian): "Лабиринт"
        case (.wordSearch, .english): "Word Search"
        case (.wordSearch, .german): "Wortsuche"
        case (.wordSearch, .russian): "Поиск слов"
        case (.battleship, .english): "Battleship"
        case (.battleship, .german): "Schiffe versenken"
        case (.battleship, .russian): "Морской бой"
        case (.dotsAndBoxes, .english): "Dots & Boxes"
        case (.dotsAndBoxes, .german): "Käsekästchen"
        case (.dotsAndBoxes, .russian): "Точки и квадраты"
        case (.ticTacToe, .english), (.ticTacToe, .german): "Tic-Tac-Toe"
        case (.ticTacToe, .russian): "Крестики-нолики"
        case (.cryptogram, .english): "Cryptogram"
        case (.cryptogram, .german): "Kryptogramm"
        case (.cryptogram, .russian): "Криптограмма"
        }
    }

    public var systemImage: String {
        switch self {
        case .sudoku4x4: "square.grid.2x2"
        case .sudoku9x9: "square.grid.3x3"
        case .maze: "point.topleft.down.to.point.bottomright.curvepath"
        case .wordSearch: "text.magnifyingglass"
        case .battleship: "ferry"
        case .dotsAndBoxes: "circle.grid.3x3"
        case .ticTacToe: "number.square"
        case .cryptogram: "key.horizontal"
        }
    }
}

/// Difficulty tier controlling clue removal, maze size, or word directions.
public enum PuzzleDifficulty: String, CaseIterable, Identifiable, Codable, Sendable {
    case easy
    case medium
    case hard

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.easy, .english): "Easy"
        case (.easy, .german): "Leicht"
        case (.easy, .russian): "Легко"
        case (.medium, .english): "Medium"
        case (.medium, .german): "Mittel"
        case (.medium, .russian): "Средне"
        case (.hard, .english): "Hard"
        case (.hard, .german): "Schwer"
        case (.hard, .russian): "Сложно"
        }
    }
}

/// Built-in themed word lists for thermal word search grids.
public enum WordSearchTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case coffee
    case tech
    case travel
    case kitchen
    case animals

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.coffee, .english): "Coffee"
        case (.coffee, .german): "Kaffee"
        case (.coffee, .russian): "Кофе"
        case (.tech, .english): "Tech"
        case (.tech, .german): "Technik"
        case (.tech, .russian): "Технологии"
        case (.travel, .english): "Travel"
        case (.travel, .german): "Reisen"
        case (.travel, .russian): "Путешествия"
        case (.kitchen, .english): "Kitchen"
        case (.kitchen, .german): "Küche"
        case (.kitchen, .russian): "Кухня"
        case (.animals, .english): "Animals"
        case (.animals, .german): "Tiere"
        case (.animals, .russian): "Животные"
        }
    }

    public var words: [String] {
        words(for: .english)
    }

    public func words(for language: AppLanguage) -> [String] {
        switch (self, language) {
        // English
        case (.coffee, .english):
            ["ESPRESSO", "LATTE", "MOCHA", "ROAST", "CREMA", "AROMA", "BREW", "BEAN", "STEAM", "FOAM", "DRIP", "MUG"]
        case (.tech, .english):
            ["SWIFT", "PIXEL", "CLOUD", "CACHE", "KERNEL", "TOKEN", "DEBUG", "ARRAY", "STACK", "FIBER", "CODE", "BYTE"]
        case (.travel, .english):
            ["PASSPORT", "COMPASS", "TICKET", "ISLAND", "HARBOR", "ROUTE", "ATLAS", "CABIN", "TRAIN", "HOTEL", "MAP", "JET"]
        case (.kitchen, .english):
            ["WHISK", "SKILLET", "PEPPER", "SAUCE", "PASTA", "OVEN", "KNIFE", "LADLE", "SPICE", "APRON", "BAKE", "SIMMER"]
        case (.animals, .english):
            ["PANTHER", "FALCON", "OTTER", "BADGER", "TIGER", "ZEBRA", "KOALA", "RAVEN", "WHALE", "LLAMA", "WOLF", "FOX"]

        // German (includes Ä, Ö, Ü; all <= 8 chars so every word fits 10×10 grids)
        case (.coffee, .german):
            ["ESPRESSO", "KAFFEE", "RÖSTUNG", "MOKKA", "BOHNE", "CREMA", "AROMA", "FILTER", "TASSE", "SCHAUM", "LATTE", "BECHER"]
        case (.tech, .german):
            ["SWIFT", "PIXEL", "CLOUD", "GERÄT", "LÜFTER", "DATEN", "MODUL", "KABEL", "SERVER", "TASTE", "CODE", "BYTE"]
        case (.travel, .german):
            ["KOMPASS", "TICKET", "INSEL", "HAFEN", "ROUTE", "ATLAS", "KABINE", "BAHN", "HOTEL", "KARTE", "FLUG", "BRÜCKE"]
        case (.kitchen, .german):
            ["PFANNE", "LÖFFEL", "PFEFFER", "SAUCE", "NUDEL", "OFEN", "MESSER", "KELLE", "GEWÜRZ", "KÜCHE", "TOPF", "TEIG"]
        case (.animals, .german):
            ["PANTHER", "FALKE", "OTTER", "DACHS", "TIGER", "ZEBRA", "KOALA", "RABE", "BÄR", "LÖWE", "WOLF", "FUCHS"]

        // Russian Cyrillic (all <= 8 chars so every word fits 10×10 grids)
        case (.coffee, .russian):
            ["ЭСПРЕССО", "ЛАТТЕ", "МОККО", "ЗЕРНО", "АРОМАТ", "ПЕНКА", "ЧАШКА", "СЛИВКИ", "ТУРКА", "ОБЖАРКА", "КОФЕ", "ФИЛЬТР"]
        case (.tech, .russian):
            ["ПИКСЕЛЬ", "ОБЛАКО", "ПАМЯТЬ", "СЕРВЕР", "МОДУЛЬ", "ЭКРАН", "СИГНАЛ", "КАБЕЛЬ", "ЯДРО", "ПОРТ", "БАЙТ", "КОД"]
        case (.travel, .russian):
            ["ПАСПОРТ", "КОМПАС", "БИЛЕТ", "ОСТРОВ", "ГАВАНЬ", "МАРШРУТ", "АТЛАС", "КАЮТА", "ПОЕЗД", "ОТЕЛЬ", "КАРТА", "САМОЛЕТ"]
        case (.kitchen, .russian):
            ["ВЕНЧИК", "ПЕРЕЦ", "СОУС", "ПАСТА", "ДУХОВКА", "НОЖ", "ЛОЖКА", "СПЕЦИИ", "ФАРТУК", "ВЫПЕЧКА", "КАСТРЮЛЯ", "БЛЮДО"]
        case (.animals, .russian):
            ["ПАНТЕРА", "СОКОЛ", "ВЫДРА", "БАРСУК", "ТИГР", "ЗЕБРА", "КОАЛА", "ВОРОН", "КИТ", "ЛАМА", "ВОЛК", "ЛИСА"]
        }
    }
}

/// Deterministic, ASCII-formatted printable puzzle with optional answer key lines.
public struct GeneratedPuzzle: Equatable, Sendable {
    public let kind: PuzzleKind
    public let title: String
    public let subtitle: String
    public let seed: UInt64
    public let puzzleLines: [String]
    public let hintLines: [String]
    public let solutionLines: [String]

    public init(
        kind: PuzzleKind,
        title: String,
        subtitle: String,
        seed: UInt64,
        puzzleLines: [String],
        hintLines: [String],
        solutionLines: [String]
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.seed = seed
        self.puzzleLines = puzzleLines
        self.hintLines = hintLines
        self.solutionLines = solutionLines
    }
}

/// Pure Foundation generator and ESC/POS formatter for thermal receipt puzzles.
public enum ThermalPuzzleEngine {
    /// Generates a deterministic puzzle matching `paperWidth` using a seeded SplitMix64 PRNG.
    public static func generate(
        kind: PuzzleKind,
        difficulty: PuzzleDifficulty = .medium,
        theme: WordSearchTheme = .coffee,
        customWords: [String] = [],
        paperWidth: PaperWidth = .mm80,
        seed: UInt64 = UInt64.random(in: 1...UInt64.max),
        language: AppLanguage = .english
    ) -> GeneratedPuzzle {
        var rng = SplitMix64(seed: seed)
        switch kind {
        case .sudoku4x4:
            return generateSudoku4x4(difficulty: difficulty, seed: seed, language: language, rng: &rng)
        case .sudoku9x9:
            return generateSudoku9x9(difficulty: difficulty, paperWidth: paperWidth, seed: seed, language: language, rng: &rng)
        case .maze:
            return generateMaze(difficulty: difficulty, paperWidth: paperWidth, seed: seed, language: language, rng: &rng)
        case .wordSearch:
            return generateWordSearch(
                difficulty: difficulty,
                theme: theme,
                customWords: customWords,
                paperWidth: paperWidth,
                seed: seed,
                language: language,
                rng: &rng
            )
        case .battleship:
            return generateBattleship(
                difficulty: difficulty,
                paperWidth: paperWidth,
                seed: seed,
                language: language,
                rng: &rng
            )
        case .dotsAndBoxes:
            return generateDotsAndBoxes(
                difficulty: difficulty,
                paperWidth: paperWidth,
                seed: seed,
                language: language
            )
        case .ticTacToe:
            return generateTicTacToe(
                difficulty: difficulty,
                paperWidth: paperWidth,
                seed: seed,
                language: language
            )
        case .cryptogram:
            return generateCryptogram(
                difficulty: difficulty,
                paperWidth: paperWidth,
                seed: seed,
                language: language,
                rng: &rng
            )
        }
    }

    /// Encodes a generated puzzle into an Epson TM-m30 ESC/POS byte stream.
    public static func buildESCPOS(
        puzzle: GeneratedPuzzle,
        includeSolution: Bool,
        settings: PrinterSettings
    ) -> Data {
        let language = settings.appLanguage
        let answerKeyHeader: String
        let seedLabel: String
        switch language {
        case .english:
            answerKeyHeader = "--- ANSWER KEY ---"
            seedLabel = "Seed #\(puzzle.seed)"
        case .german:
            answerKeyHeader = "--- LÖSUNG ---"
            seedLabel = "Startwert #\(puzzle.seed)"
        case .russian:
            answerKeyHeader = "--- ОТВЕТЫ ---"
            seedLabel = "Сид #\(puzzle.seed)"
        }

        return ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            builder.initialize()
            builder.codePage(settings.codePage)
            builder.defaultLineSpacing()

            // Header
            builder.alignment(.center)
            builder.bold(true)
            builder.textSize(width: .x1, height: .x2)
            builder.line(puzzle.title, wrap: true)
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)

            if !puzzle.subtitle.isEmpty {
                builder.line(puzzle.subtitle, wrap: true)
            }

            builder.alignment(.left)
            builder.horizontalRule(character: "=")

            // Puzzle body
            builder.alignment(.center)
            for line in puzzle.puzzleLines {
                builder.line(line, wrap: false)
            }

            // Hints / word bank
            if !puzzle.hintLines.isEmpty {
                builder.alignment(.left)
                builder.horizontalRule(character: "-")
                for hint in puzzle.hintLines {
                    builder.line(hint, wrap: true)
                }
            }

            // Optional answer key
            if includeSolution && !puzzle.solutionLines.isEmpty {
                builder.feed(lines: 2)
                builder.alignment(.center)
                builder.bold(true)
                builder.line(answerKeyHeader, wrap: false)
                builder.bold(false)
                builder.feed(lines: 1)
                for line in puzzle.solutionLines {
                    builder.line(line, wrap: false)
                }
            }

            // Localized seed footer
            builder.feed(lines: 1)
            builder.alignment(.center)
            builder.font(.fontB)
            builder.line(seedLabel, wrap: false)
            builder.font(.fontA)

            if settings.extraFeedLinesBeforeCut > 0 {
                builder.feed(lines: settings.extraFeedLinesBeforeCut)
            }
            if settings.autoCut {
                builder.cut(mode: settings.cutMode)
            }
        }
    }

    // MARK: - Deterministic PRNG (SplitMix64)

    private struct SplitMix64: RandomNumberGenerator, Sendable {
        private var state: UInt64

        init(seed: UInt64) {
            self.state = seed
        }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        mutating func nextInt(upperBound: Int) -> Int {
            guard upperBound > 0 else { return 0 }
            return Int(next(upperBound: UInt64(upperBound)))
        }

        mutating func nextBool() -> Bool {
            (next() & 1) == 1
        }

        mutating func shuffle<T>(_ array: inout [T]) {
            guard array.count > 1 else { return }
            for i in stride(from: array.count - 1, through: 1, by: -1) {
                let j = nextInt(upperBound: i + 1)
                array.swapAt(i, j)
            }
        }
    }

    // MARK: - Sudoku 4x4

    private static func generateSudoku4x4(
        difficulty: PuzzleDifficulty,
        seed: UInt64,
        language: AppLanguage,
        rng: inout SplitMix64
    ) -> GeneratedPuzzle {
        let base: [[Int]] = [
            [1, 2, 3, 4],
            [3, 4, 1, 2],
            [2, 1, 4, 3],
            [4, 3, 2, 1]
        ]
        let solution = transformSudokuGrid(base: base, boxSize: 2, rng: &rng)
        let removeCount: Int
        switch difficulty {
        case .easy: removeCount = 5
        case .medium: removeCount = 7
        case .hard: removeCount = 9
        }
        let puzzle = punchHoles(in: solution, removeCount: removeCount, rng: &rng)

        let puzzleLines = formatSudoku4x4(puzzle)
        let solutionLines = formatSudoku4x4(solution)
        let clues = 16 - removeCount
        let diffName = difficulty.displayName(for: language)

        let title: String
        let subtitle: String
        let hintLines: [String]
        switch language {
        case .english:
            title = "SUDOKU 4x4"
            subtitle = "\(diffName) - Mini Grid"
            hintLines = [
                "Each row, col & 2x2 box: 1-4.",
                "Clues: \(clues)/16  |  Blanks: \(removeCount)"
            ]
        case .german:
            title = "SUDOKU 4x4"
            subtitle = "\(diffName) - Mini-Raster"
            hintLines = [
                "Zeile, Spalte & 2x2-Box: 1-4.",
                "Vorgaben: \(clues)/16 | Leer: \(removeCount)"
            ]
        case .russian:
            title = "СУДОКУ 4x4"
            subtitle = "\(diffName) - мини-сетка"
            hintLines = [
                "Строка, столб. и 2x2: 1-4.",
                "Дано: \(clues)/16 | Пустых: \(removeCount)"
            ]
        }

        return GeneratedPuzzle(
            kind: .sudoku4x4,
            title: title,
            subtitle: subtitle,
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func formatSudoku4x4(_ grid: [[Int]]) -> [String] {
        let border = "+-----+-----+"
        var lines: [String] = [border]
        for r in 0..<4 {
            let cells = grid[r].map { $0 == 0 ? "." : String($0) }
            lines.append("| \(cells[0]) \(cells[1]) | \(cells[2]) \(cells[3]) |")
            if r == 1 || r == 3 {
                lines.append(border)
            }
        }
        return lines
    }

    // MARK: - Sudoku 9x9

    private static func generateSudoku9x9(
        difficulty: PuzzleDifficulty,
        paperWidth: PaperWidth,
        seed: UInt64,
        language: AppLanguage,
        rng: inout SplitMix64
    ) -> GeneratedPuzzle {
        var base = [[Int]](repeating: [Int](repeating: 0, count: 9), count: 9)
        for r in 0..<9 {
            for c in 0..<9 {
                base[r][c] = ((r * 3 + r / 3 + c) % 9) + 1
            }
        }
        let solution = transformSudokuGrid(base: base, boxSize: 3, rng: &rng)
        let removeCount: Int
        switch difficulty {
        case .easy: removeCount = 34
        case .medium: removeCount = 46
        case .hard: removeCount = 54
        }
        let puzzle = punchHoles(in: solution, removeCount: removeCount, rng: &rng)

        let puzzleLines = formatSudoku9x9(puzzle, paperWidth: paperWidth)
        let solutionLines = formatSudoku9x9(solution, paperWidth: paperWidth)
        let clues = 81 - removeCount
        let diffName = difficulty.displayName(for: language)

        let title: String
        let subtitle: String
        let hintLines: [String]
        switch language {
        case .english:
            title = "SUDOKU 9x9"
            subtitle = "\(diffName) - Classic Grid"
            hintLines = [
                "Each row, col & 3x3 box: 1-9.",
                "Clues: \(clues)/81  |  Blanks: \(removeCount)"
            ]
        case .german:
            title = "SUDOKU 9x9"
            subtitle = "\(diffName) - Klassik"
            hintLines = [
                "Zeile, Spalte & 3x3-Box: 1-9.",
                "Vorgaben: \(clues)/81 | Leer: \(removeCount)"
            ]
        case .russian:
            title = "СУДОКУ 9x9"
            subtitle = "\(diffName) - классика"
            hintLines = [
                "Строка, столб. и 3x3: 1-9.",
                "Дано: \(clues)/81 | Пустых: \(removeCount)"
            ]
        }

        return GeneratedPuzzle(
            kind: .sudoku9x9,
            title: title,
            subtitle: subtitle,
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func formatSudoku9x9(_ grid: [[Int]], paperWidth: PaperWidth) -> [String] {
        switch paperWidth {
        case .mm80:
            // 37 characters wide (fits comfortably inside 48-col 80mm Font A)
            let boxBorder = "+===+===+===+===+===+===+===+===+===+"
            let innerBorder = "+---+---+---+---+---+---+---+---+---+"
            var lines: [String] = [boxBorder]
            for r in 0..<9 {
                let rowStr = grid[r].map { $0 == 0 ? " " : String($0) }.joined(separator: " | ")
                lines.append("| \(rowStr) |")
                if r == 2 || r == 5 || r == 8 {
                    lines.append(boxBorder)
                } else {
                    lines.append(innerBorder)
                }
            }
            return lines
        case .mm58:
            // 25 characters wide (fits cleanly inside 35-col 58mm Font A)
            let border = "+-------+-------+-------+"
            var lines: [String] = [border]
            for r in 0..<9 {
                let c = grid[r].map { $0 == 0 ? "." : String($0) }
                lines.append("| \(c[0]) \(c[1]) \(c[2]) | \(c[3]) \(c[4]) \(c[5]) | \(c[6]) \(c[7]) \(c[8]) |")
                if r == 2 || r == 5 || r == 8 {
                    lines.append(border)
                }
            }
            return lines
        }
    }

    /// Applies validity-preserving digit, band/stack, row/col, and transpose permutations.
    private static func transformSudokuGrid(
        base: [[Int]],
        boxSize: Int,
        rng: inout SplitMix64
    ) -> [[Int]] {
        let size = boxSize * boxSize

        var digits = Array(1...size)
        rng.shuffle(&digits)

        var bandOrder = Array(0..<boxSize)
        rng.shuffle(&bandOrder)
        var rowOrder: [Int] = []
        rowOrder.reserveCapacity(size)
        for band in bandOrder {
            var localRows = Array(0..<boxSize)
            rng.shuffle(&localRows)
            for localRow in localRows {
                rowOrder.append(band * boxSize + localRow)
            }
        }

        var stackOrder = Array(0..<boxSize)
        rng.shuffle(&stackOrder)
        var colOrder: [Int] = []
        colOrder.reserveCapacity(size)
        for stack in stackOrder {
            var localCols = Array(0..<boxSize)
            rng.shuffle(&localCols)
            for localCol in localCols {
                colOrder.append(stack * boxSize + localCol)
            }
        }

        let transpose = rng.nextBool()
        var result = [[Int]](repeating: [Int](repeating: 0, count: size), count: size)
        for r in 0..<size {
            for c in 0..<size {
                let srcR = rowOrder[r]
                let srcC = colOrder[c]
                let value = digits[base[srcR][srcC] - 1]
                if transpose {
                    result[c][r] = value
                } else {
                    result[r][c] = value
                }
            }
        }
        return result
    }

    private static func punchHoles(
        in solution: [[Int]],
        removeCount: Int,
        rng: inout SplitMix64
    ) -> [[Int]] {
        let size = solution.count
        var indices = Array(0..<(size * size))
        rng.shuffle(&indices)
        var puzzle = solution
        let count = min(max(0, removeCount), indices.count)
        for i in 0..<count {
            let idx = indices[i]
            puzzle[idx / size][idx % size] = 0
        }
        return puzzle
    }

    // MARK: - Maze

    private struct GridPoint: Hashable {
        let row: Int
        let col: Int
    }

    private struct GridEdge: Hashable {
        let a: GridPoint
        let b: GridPoint

        init(_ p1: GridPoint, _ p2: GridPoint) {
            if p1.row < p2.row || (p1.row == p2.row && p1.col <= p2.col) {
                self.a = p1
                self.b = p2
            } else {
                self.a = p2
                self.b = p1
            }
        }
    }

    private static func generateMaze(
        difficulty: PuzzleDifficulty,
        paperWidth: PaperWidth,
        seed: UInt64,
        language: AppLanguage,
        rng: inout SplitMix64
    ) -> GeneratedPuzzle {
        let cols: Int
        let rows: Int
        switch (paperWidth, difficulty) {
        case (.mm80, .easy): (cols, rows) = (11, 7)     // width 23
        case (.mm80, .medium): (cols, rows) = (15, 11)  // width 31
        case (.mm80, .hard): (cols, rows) = (19, 13)    // width 39
        case (.mm58, .easy): (cols, rows) = (9, 7)      // width 19
        case (.mm58, .medium): (cols, rows) = (11, 9)   // width 23
        case (.mm58, .hard): (cols, rows) = (15, 11)    // width 31
        }

        // Iterative recursive-backtracking DFS builds a perfect spanning tree over all cells.
        var visited = [[Bool]](repeating: [Bool](repeating: false, count: cols), count: rows)
        var openPassages = Set<GridEdge>()
        let start = GridPoint(row: 0, col: 0)
        let goal = GridPoint(row: rows - 1, col: cols - 1)
        let directions: [(Int, Int)] = [(-1, 0), (1, 0), (0, -1), (0, 1)]

        visited[start.row][start.col] = true
        var stack: [GridPoint] = [start]

        while let current = stack.last {
            var unvisitedNeighbors: [GridPoint] = []
            for (dr, dc) in directions {
                let nr = current.row + dr
                let nc = current.col + dc
                if nr >= 0 && nr < rows && nc >= 0 && nc < cols && !visited[nr][nc] {
                    unvisitedNeighbors.append(GridPoint(row: nr, col: nc))
                }
            }
            if unvisitedNeighbors.isEmpty {
                stack.removeLast()
            } else {
                let chosen = unvisitedNeighbors[rng.nextInt(upperBound: unvisitedNeighbors.count)]
                visited[chosen.row][chosen.col] = true
                openPassages.insert(GridEdge(current, chosen))
                stack.append(chosen)
            }
        }

        // Solve from S to E via BFS.
        var bfsVisited = Set<GridPoint>([start])
        var parent: [GridPoint: GridPoint] = [:]
        var queue: [GridPoint] = [start]
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            if current == goal {
                break
            }
            for (dr, dc) in directions {
                let nr = current.row + dr
                let nc = current.col + dc
                guard nr >= 0 && nr < rows && nc >= 0 && nc < cols else { continue }
                let neighbor = GridPoint(row: nr, col: nc)
                guard !bfsVisited.contains(neighbor),
                      openPassages.contains(GridEdge(current, neighbor)) else { continue }
                bfsVisited.insert(neighbor)
                parent[neighbor] = current
                queue.append(neighbor)
            }
        }

        var pathPoints = Set<GridPoint>()
        var pathEdges = Set<GridEdge>()
        var pathSteps = 0
        var cursor: GridPoint? = goal
        while let node = cursor {
            pathPoints.insert(node)
            pathSteps += 1
            if let prev = parent[node] {
                pathEdges.insert(GridEdge(node, prev))
                cursor = prev
            } else {
                cursor = nil
            }
        }

        let puzzleLines = renderMaze(
            rows: rows,
            cols: cols,
            openPassages: openPassages,
            solutionPoints: nil,
            solutionEdges: nil
        )
        let solutionLines = renderMaze(
            rows: rows,
            cols: cols,
            openPassages: openPassages,
            solutionPoints: pathPoints,
            solutionEdges: pathEdges
        )

        let moves = max(0, pathSteps - 1)
        let diffName = difficulty.displayName(for: language)
        let title: String
        let subtitle: String
        let hintLines: [String]
        switch language {
        case .english:
            title = "THERMAL MAZE"
            subtitle = "\(diffName) - \(cols)x\(rows) Cells"
            hintLines = [
                "Find the path from S to E.",
                "Shortest path: \(moves) moves"
            ]
        case .german:
            title = "LABYRINTH"
            subtitle = "\(diffName) - \(cols)x\(rows) Felder"
            hintLines = [
                "Finde den Weg von S nach E.",
                "Kürzester Weg: \(moves) Züge"
            ]
        case .russian:
            title = "ЛАБИРИНТ"
            subtitle = "\(diffName) - \(cols)x\(rows) клеток"
            hintLines = [
                "Найдите путь от S до E.",
                "Кратчайший путь: \(moves) ходов"
            ]
        }

        return GeneratedPuzzle(
            kind: .maze,
            title: title,
            subtitle: subtitle,
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func renderMaze(
        rows: Int,
        cols: Int,
        openPassages: Set<GridEdge>,
        solutionPoints: Set<GridPoint>?,
        solutionEdges: Set<GridEdge>?
    ) -> [String] {
        var lines: [String] = []
        lines.reserveCapacity(rows * 2 + 1)

        // Top outer border
        lines.append(String(repeating: "+-", count: cols) + "+")

        for r in 0..<rows {
            // Cell row
            var cellLine = "|"
            cellLine.reserveCapacity(cols * 2 + 1)
            for c in 0..<cols {
                let point = GridPoint(row: r, col: c)
                if r == 0 && c == 0 {
                    cellLine.append("S")
                } else if r == rows - 1 && c == cols - 1 {
                    cellLine.append("E")
                } else if let solutionPoints, solutionPoints.contains(point) {
                    cellLine.append("*")
                } else {
                    cellLine.append(" ")
                }

                if c == cols - 1 {
                    cellLine.append("|")
                } else {
                    let edge = GridEdge(point, GridPoint(row: r, col: c + 1))
                    if !openPassages.contains(edge) {
                        cellLine.append("|")
                    } else if let solutionEdges, solutionEdges.contains(edge) {
                        cellLine.append("*")
                    } else {
                        cellLine.append(" ")
                    }
                }
            }
            lines.append(cellLine)

            // Bottom wall row of row `r`
            if r == rows - 1 {
                lines.append(String(repeating: "+-", count: cols) + "+")
            } else {
                var wallLine = "+"
                wallLine.reserveCapacity(cols * 2 + 1)
                for c in 0..<cols {
                    let edge = GridEdge(GridPoint(row: r, col: c), GridPoint(row: r + 1, col: c))
                    if !openPassages.contains(edge) {
                        wallLine.append("-")
                    } else if let solutionEdges, solutionEdges.contains(edge) {
                        wallLine.append("*")
                    } else {
                        wallLine.append(" ")
                    }
                    wallLine.append("+")
                }
                lines.append(wallLine)
            }
        }

        return lines
    }

    // MARK: - Word Search

    private static func generateWordSearch(
        difficulty: PuzzleDifficulty,
        theme: WordSearchTheme,
        customWords: [String],
        paperWidth: PaperWidth,
        seed: UInt64,
        language: AppLanguage,
        rng: inout SplitMix64
    ) -> GeneratedPuzzle {
        let size = (paperWidth == .mm80) ? 12 : 10
        let sanitizedCustom = sanitizeWords(customWords, maxLength: size, language: language)
        let usingCustom = !sanitizedCustom.isEmpty

        let maxWords: Int
        if usingCustom {
            maxWords = min(12, sanitizedCustom.count)
        } else {
            switch (paperWidth, difficulty) {
            case (.mm80, .easy): maxWords = 8
            case (.mm80, .medium): maxWords = 10
            case (.mm80, .hard): maxWords = 12
            case (.mm58, .easy): maxWords = 7
            case (.mm58, .medium): maxWords = 8
            case (.mm58, .hard): maxWords = 9
            }
        }

        var candidatePool = usingCustom
            ? sanitizedCustom
            : sanitizeWords(theme.words(for: language), maxLength: size, language: language)
        if !usingCustom {
            rng.shuffle(&candidatePool)
        }
        let selectedWords = Array(candidatePool.prefix(maxWords))
            .sorted { $0.count > $1.count || ($0.count == $1.count && $0 < $1) }

        let directions: [(Int, Int)]
        switch difficulty {
        case .easy:
            directions = [(0, 1), (1, 0)]
        case .medium:
            directions = [(0, 1), (1, 0), (1, 1), (-1, 1)]
        case .hard:
            directions = [(0, 1), (1, 0), (0, -1), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)]
        }

        var grid = [[Character?]](repeating: [Character?](repeating: nil, count: size), count: size)
        var mask = [[Bool]](repeating: [Bool](repeating: false, count: size), count: size)
        var placedWords: [String] = []

        for word in selectedWords {
            let chars = Array(word)
            if placeWord(chars, in: &grid, mask: &mask, directions: directions, rng: &rng) {
                placedWords.append(word)
            }
        }

        let alphabet = fillerAlphabet(for: language)
        var puzzleGrid = [[Character]](repeating: [Character](repeating: alphabet[0], count: size), count: size)
        var solutionGrid = [[Character]](repeating: [Character](repeating: ".", count: size), count: size)

        for r in 0..<size {
            for c in 0..<size {
                if let ch = grid[r][c] {
                    puzzleGrid[r][c] = ch
                    if mask[r][c] {
                        solutionGrid[r][c] = ch
                    }
                } else {
                    puzzleGrid[r][c] = alphabet[rng.nextInt(upperBound: alphabet.count)]
                }
            }
        }

        let puzzleLines = formatWordSearchGrid(puzzleGrid)
        let solutionLines = formatWordSearchGrid(solutionGrid)

        let sortedBank = placedWords.sorted()
        let maxCols = paperWidth.charactersPerLineFontA
        let title: String
        let customLabel: String
        let headerText: String
        switch language {
        case .english:
            title = "WORD SEARCH"
            customLabel = "Custom List"
            switch difficulty {
            case .easy: headerText = "Find \(sortedBank.count) words (Across/Down):"
            case .medium: headerText = "Find \(sortedBank.count) words (Across/Down/Diag):"
            case .hard: headerText = "Find \(sortedBank.count) words (All 8 Directions):"
            }
        case .german:
            title = "WORTSUCHE"
            customLabel = "Eigene Liste"
            switch difficulty {
            case .easy: headerText = "Finde \(sortedBank.count) Wörter (Waag./Senkr.):"
            case .medium: headerText = "Finde \(sortedBank.count) Wörter (+Diagonal):"
            case .hard: headerText = "Finde \(sortedBank.count) Wörter (8 Richtungen):"
            }
        case .russian:
            title = "ПОИСК СЛОВ"
            customLabel = "Свой список"
            switch difficulty {
            case .easy: headerText = "Слов: \(sortedBank.count) (гор./верт.):"
            case .medium: headerText = "Слов: \(sortedBank.count) (+диагональ):"
            case .hard: headerText = "Слов: \(sortedBank.count) (8 направлений):"
            }
        }

        var hintLines = TextLayoutEngine.wrap(headerText, maxColumns: maxCols)
        let bankText = sortedBank.joined(separator: "  ")
        hintLines.append(contentsOf: TextLayoutEngine.wrap(bankText, maxColumns: maxCols))

        let subtitleTheme = usingCustom ? customLabel : theme.displayName(for: language)
        return GeneratedPuzzle(
            kind: .wordSearch,
            title: title,
            subtitle: "\(subtitleTheme) - \(difficulty.displayName(for: language))",
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func fillerAlphabet(for language: AppLanguage) -> [Character] {
        switch language {
        case .english:
            Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        case .german:
            Array("ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ")
        case .russian:
            Array("АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ")
        }
    }

    private static func sanitizeWords(
        _ rawWords: [String],
        maxLength: Int,
        language: AppLanguage
    ) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in rawWords {
            let normalized: String
            switch language {
            case .english:
                normalized = raw.uppercased()
            case .german:
                normalized = raw
                    .replacingOccurrences(of: "ß", with: "SS")
                    .replacingOccurrences(of: "ẞ", with: "SS")
                    .uppercased()
            case .russian:
                normalized = raw.uppercased()
                    .replacingOccurrences(of: "Ё", with: "Е")
            }

            let cleaned = String(
                normalized.unicodeScalars.filter { scalar in
                    let v = scalar.value
                    switch language {
                    case .english:
                        return v >= 0x41 && v <= 0x5A // ASCII A-Z
                    case .german:
                        return (v >= 0x41 && v <= 0x5A) || v == 0xC4 || v == 0xD6 || v == 0xDC // A-Z, Ä, Ö, Ü
                    case .russian:
                        return v >= 0x410 && v <= 0x42F // Cyrillic А-Я (Ё mapped to Е above)
                    }
                }.map(Character.init)
            )
            guard cleaned.count >= 2, cleaned.count <= maxLength, !seen.contains(cleaned) else {
                continue
            }
            seen.insert(cleaned)
            result.append(cleaned)
        }
        return result
    }

    private static func placeWord(
        _ chars: [Character],
        in grid: inout [[Character?]],
        mask: inout [[Bool]],
        directions: [(Int, Int)],
        rng: inout SplitMix64
    ) -> Bool {
        let size = grid.count
        guard !chars.isEmpty, chars.count <= size else { return false }

        // Fast randomized attempts first.
        for _ in 0..<150 {
            let dir = directions[rng.nextInt(upperBound: directions.count)]
            let row = rng.nextInt(upperBound: size)
            let col = rng.nextInt(upperBound: size)
            if canPlace(chars, row: row, col: col, dr: dir.0, dc: dir.1, in: grid) {
                writeWord(chars, row: row, col: col, dr: dir.0, dc: dir.1, in: &grid, mask: &mask)
                return true
            }
        }

        // Fallback deterministic shuffled search over all placements.
        var shuffledDirs = directions
        rng.shuffle(&shuffledDirs)
        var rows = Array(0..<size)
        var cols = Array(0..<size)
        rng.shuffle(&rows)
        rng.shuffle(&cols)

        for dir in shuffledDirs {
            for row in rows {
                for col in cols where canPlace(chars, row: row, col: col, dr: dir.0, dc: dir.1, in: grid) {
                    writeWord(chars, row: row, col: col, dr: dir.0, dc: dir.1, in: &grid, mask: &mask)
                    return true
                }
            }
        }

        return false
    }

    private static func canPlace(
        _ chars: [Character],
        row: Int,
        col: Int,
        dr: Int,
        dc: Int,
        in grid: [[Character?]]
    ) -> Bool {
        let size = grid.count
        let endRow = row + dr * (chars.count - 1)
        let endCol = col + dc * (chars.count - 1)
        guard endRow >= 0 && endRow < size && endCol >= 0 && endCol < size else {
            return false
        }
        for i in 0..<chars.count {
            let r = row + dr * i
            let c = col + dc * i
            if let existing = grid[r][c], existing != chars[i] {
                return false
            }
        }
        return true
    }

    private static func writeWord(
        _ chars: [Character],
        row: Int,
        col: Int,
        dr: Int,
        dc: Int,
        in grid: inout [[Character?]],
        mask: inout [[Bool]]
    ) {
        for i in 0..<chars.count {
            let r = row + dr * i
            let c = col + dc * i
            grid[r][c] = chars[i]
            mask[r][c] = true
        }
    }

    private static func formatWordSearchGrid(_ grid: [[Character]]) -> [String] {
        let size = grid.count
        let border = "+" + String(repeating: "-", count: size * 2 + 1) + "+"
        var lines: [String] = [border]
        lines.reserveCapacity(size + 2)
        for row in grid {
            let spaced = row.map(String.init).joined(separator: " ")
            lines.append("| \(spaced) |")
        }
        lines.append(border)
        return lines
    }

    // MARK: - Battleship (2-Player Tear-Off Sheet)

    private struct PlacedShip {
        let start: GridPoint
        let end: GridPoint
        let length: Int

        var label: String {
            let colLetters = Array("ABCDEFGHIJ")
            let s = "\(colLetters[start.col])\(start.row + 1)"
            let e = "\(colLetters[end.col])\(end.row + 1)"
            return "\(s)-\(e)"
        }
    }

    private static func generateBattleship(
        difficulty: PuzzleDifficulty,
        paperWidth: PaperWidth,
        seed: UInt64,
        language: AppLanguage,
        rng: inout SplitMix64
    ) -> GeneratedPuzzle {
        let size: Int
        let shipLengths: [Int]
        switch difficulty {
        case .easy:
            size = 6
            shipLengths = [3, 2, 2]
        case .medium:
            size = 8
            shipLengths = [4, 3, 2, 2]
        case .hard:
            size = 10
            shipLengths = [5, 4, 3, 3, 2]
        }

        let p1 = placeFleet(size: size, lengths: shipLengths, rng: &rng)
        let p2 = placeFleet(size: size, lengths: shipLengths, rng: &rng)

        let title: String
        let subtitle: String
        let p1FleetLabel: String
        let p1RadarLabel: String
        let p2FleetLabel: String
        let p2RadarLabel: String
        let cutLine: String
        let hintLines: [String]
        let p1KeyPrefix: String
        let p2KeyPrefix: String

        let fleetText = shipLengths.map(String.init).joined(separator: ",")
        let diffName = difficulty.displayName(for: language)

        switch language {
        case .english:
            title = "BATTLESHIP"
            subtitle = "\(diffName) - \(size)x\(size) (2P)"
            p1FleetLabel = "PLAYER 1 - YOUR FLEET (#)"
            p1RadarLabel = "PLAYER 1 - ENEMY RADAR"
            p2FleetLabel = "PLAYER 2 - YOUR FLEET (#)"
            p2RadarLabel = "PLAYER 2 - ENEMY RADAR"
            cutLine = "- - - 8< CUT HERE - - -"
            hintLines = [
                "Ships: \(fleetText)",
                "#=Ship  X=Hit  o=Miss",
                "Tear along 8< before playing."
            ]
            p1KeyPrefix = "P1 Fleet: "
            p2KeyPrefix = "P2 Fleet: "
        case .german:
            title = "SCHIFFE VERSENKEN"
            subtitle = "\(diffName) - \(size)x\(size) (2S)"
            p1FleetLabel = "SPIELER 1 - EIGENE FLOTTE (#)"
            p1RadarLabel = "SPIELER 1 - GEGNER-RADAR"
            p2FleetLabel = "SPIELER 2 - EIGENE FLOTTE (#)"
            p2RadarLabel = "SPIELER 2 - GEGNER-RADAR"
            cutLine = "- - - 8< HIER SCHNEIDEN - - -"
            hintLines = [
                "Schiffe: \(fleetText)",
                "#=Schiff  X=Treffer  o=Wasser",
                "Vor Spielstart bei 8< trennen."
            ]
            p1KeyPrefix = "S1 Flotte: "
            p2KeyPrefix = "S2 Flotte: "
        case .russian:
            title = "МОРСКОЙ БОЙ"
            subtitle = "\(diffName) - \(size)x\(size) (2И)"
            p1FleetLabel = "ИГРОК 1 - ВАШ ФЛОТ (#)"
            p1RadarLabel = "ИГРОК 1 - РАДАР ВРАГА"
            p2FleetLabel = "ИГРОК 2 - ВАШ ФЛОТ (#)"
            p2RadarLabel = "ИГРОК 2 - РАДАР ВРАГА"
            cutLine = "- - - 8< ОТРЕЗАТЬ ЗДЕСЬ - - -"
            hintLines = [
                "Корабли: \(fleetText)",
                "#=Корабль  X=Попал  o=Мимо",
                "Разрежьте по 8< перед игрой."
            ]
            p1KeyPrefix = "И1 Флот: "
            p2KeyPrefix = "И2 Флот: "
        }

        let emptyGrid = [[Bool]](repeating: [Bool](repeating: false, count: size), count: size)
        var puzzleLines: [String] = []
        puzzleLines.append(p1FleetLabel)
        puzzleLines.append(contentsOf: formatBattleshipGrid(p1.grid, size: size))
        puzzleLines.append("")
        puzzleLines.append(p1RadarLabel)
        puzzleLines.append(contentsOf: formatBattleshipGrid(emptyGrid, size: size))
        puzzleLines.append("")
        puzzleLines.append(cutLine)
        puzzleLines.append("")
        puzzleLines.append(p2FleetLabel)
        puzzleLines.append(contentsOf: formatBattleshipGrid(p2.grid, size: size))
        puzzleLines.append("")
        puzzleLines.append(p2RadarLabel)
        puzzleLines.append(contentsOf: formatBattleshipGrid(emptyGrid, size: size))

        let maxCols = paperWidth.charactersPerLineFontA
        var solutionLines: [String] = []
        solutionLines.append(contentsOf: TextLayoutEngine.wrap(
            p1KeyPrefix + p1.ships.map(\.label).joined(separator: ", "),
            maxColumns: maxCols
        ))
        solutionLines.append(contentsOf: TextLayoutEngine.wrap(
            p2KeyPrefix + p2.ships.map(\.label).joined(separator: ", "),
            maxColumns: maxCols
        ))

        return GeneratedPuzzle(
            kind: .battleship,
            title: title,
            subtitle: subtitle,
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func placeFleet(
        size: Int,
        lengths: [Int],
        rng: inout SplitMix64
    ) -> (grid: [[Bool]], ships: [PlacedShip]) {
        // Attempt spacing rule first (no adjacent ships); fall back to strict non-overlap.
        for requireBuffer in [true, false] {
            for _ in 0..<25 {
                var grid = [[Bool]](repeating: [Bool](repeating: false, count: size), count: size)
                var ships: [PlacedShip] = []
                var allPlaced = true
                for len in lengths {
                    guard let placed = placeSingleShip(
                        length: len,
                        size: size,
                        requireBuffer: requireBuffer,
                        grid: &grid,
                        rng: &rng
                    ) else {
                        allPlaced = false
                        break
                    }
                    ships.append(placed)
                }
                if allPlaced {
                    return (grid, ships)
                }
            }
        }

        // Deterministic fallback: pack horizontally on separate rows (always fits 6/8/10 grids).
        var grid = [[Bool]](repeating: [Bool](repeating: false, count: size), count: size)
        var ships: [PlacedShip] = []
        for (idx, len) in lengths.enumerated() {
            let row = idx % size
            let startCol = 0
            let clampedLen = min(len, size)
            for c in startCol..<(startCol + clampedLen) {
                grid[row][c] = true
            }
            ships.append(PlacedShip(
                start: GridPoint(row: row, col: startCol),
                end: GridPoint(row: row, col: startCol + clampedLen - 1),
                length: clampedLen
            ))
        }
        return (grid, ships)
    }

    private static func placeSingleShip(
        length: Int,
        size: Int,
        requireBuffer: Bool,
        grid: inout [[Bool]],
        rng: inout SplitMix64
    ) -> PlacedShip? {
        for _ in 0..<120 {
            let horizontal = rng.nextBool()
            let maxRow = horizontal ? size : size - length + 1
            let maxCol = horizontal ? size - length + 1 : size
            guard maxRow > 0, maxCol > 0 else { return nil }
            let r0 = rng.nextInt(upperBound: maxRow)
            let c0 = rng.nextInt(upperBound: maxCol)
            let dr = horizontal ? 0 : 1
            let dc = horizontal ? 1 : 0

            var ok = true
            for i in 0..<length {
                let r = r0 + dr * i
                let c = c0 + dc * i
                if requireBuffer {
                    for nr in max(0, r - 1)...min(size - 1, r + 1) {
                        for nc in max(0, c - 1)...min(size - 1, c + 1) where grid[nr][nc] {
                            ok = false
                            break
                        }
                        if !ok { break }
                    }
                } else if grid[r][c] {
                    ok = false
                }
                if !ok { break }
            }
            if ok {
                for i in 0..<length {
                    grid[r0 + dr * i][c0 + dc * i] = true
                }
                return PlacedShip(
                    start: GridPoint(row: r0, col: c0),
                    end: GridPoint(row: r0 + dr * (length - 1), col: c0 + dc * (length - 1)),
                    length: length
                )
            }
        }
        return nil
    }

    private static func formatBattleshipGrid(_ grid: [[Bool]], size: Int) -> [String] {
        let letters = Array("ABCDEFGHIJ").prefix(size).map(String.init).joined(separator: " ")
        let header = "    \(letters)"
        let border = "  +" + String(repeating: "-", count: size * 2 + 1) + "+"
        var lines: [String] = [header, border]
        lines.reserveCapacity(size + 3)
        for r in 0..<size {
            let rowLabel = r + 1 < 10 ? " \(r + 1)" : "\(r + 1)"
            let cells = grid[r].map { $0 ? "#" : "." }.joined(separator: " ")
            lines.append("\(rowLabel)| \(cells) |")
        }
        lines.append(border)
        return lines
    }

    // MARK: - Dots & Boxes

    private static func generateDotsAndBoxes(
        difficulty: PuzzleDifficulty,
        paperWidth: PaperWidth,
        seed: UInt64,
        language: AppLanguage
    ) -> GeneratedPuzzle {
        let boxCols: Int
        let boxRows: Int
        switch (paperWidth, difficulty) {
        case (.mm80, .easy): (boxCols, boxRows) = (4, 4)
        case (.mm80, .medium): (boxCols, boxRows) = (6, 6)
        case (.mm80, .hard): (boxCols, boxRows) = (8, 7)
        case (.mm58, .easy): (boxCols, boxRows) = (4, 4)
        case (.mm58, .medium): (boxCols, boxRows) = (5, 5)
        case (.mm58, .hard): (boxCols, boxRows) = (6, 6)
        }

        let dotRow = (0...boxCols).map { _ in "o" }.joined(separator: "   ")
        var puzzleLines: [String] = []
        for r in 0...boxRows {
            puzzleLines.append(dotRow)
            if r < boxRows {
                puzzleLines.append("")
            }
        }

        let p1: String
        let p2: String
        let title: String
        let subtitle: String
        let hintLines: [String]
        let solutionLines: [String]
        let totalBoxes = boxCols * boxRows
        let diffName = difficulty.displayName(for: language)

        switch language {
        case .english:
            title = "DOTS & BOXES"
            subtitle = "\(diffName) - \(boxCols)x\(boxRows) Boxes"
            p1 = "P1"
            p2 = "P2"
            hintLines = [
                "Draw 1 line per turn between dots.",
                "Close a box = mark & go again.",
                "Total boxes: \(totalBoxes)"
            ]
            solutionLines = [
                "Example closed box:",
                "o---o",
                "| A |",
                "o---o"
            ]
        case .german:
            title = "KÄSEKÄSTCHEN"
            subtitle = "\(diffName) - \(boxCols)x\(boxRows) Felder"
            p1 = "S1"
            p2 = "S2"
            hintLines = [
                "1 Linie pro Zug ziehen.",
                "Feld zu = markieren & noch mal.",
                "Felder gesamt: \(totalBoxes)"
            ]
            solutionLines = [
                "Beispiel geschlossenes Feld:",
                "o---o",
                "| A |",
                "o---o"
            ]
        case .russian:
            title = "ТОЧКИ И КВАДРАТЫ"
            subtitle = "\(diffName) - \(boxCols)x\(boxRows) клеток"
            p1 = "И1"
            p2 = "И2"
            hintLines = [
                "1 линия за ход между точками.",
                "Закрыл квадрат = еще один ход.",
                "Всего квадратов: \(totalBoxes)"
            ]
            solutionLines = [
                "Пример закрытого квадрата:",
                "o---o",
                "| A |",
                "o---o"
            ]
        }

        puzzleLines.append("")
        let scoreBorder = "+-------------+-------------+"
        puzzleLines.append(scoreBorder)
        puzzleLines.append("| \(p1): [     ] | \(p2): [     ] |")
        puzzleLines.append(scoreBorder)

        return GeneratedPuzzle(
            kind: .dotsAndBoxes,
            title: title,
            subtitle: subtitle,
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    // MARK: - Tic-Tac-Toe (6-Pack Tournament Sheet)

    private static func generateTicTacToe(
        difficulty: PuzzleDifficulty,
        paperWidth: PaperWidth,
        seed: UInt64,
        language: AppLanguage
    ) -> GeneratedPuzzle {
        let gap = (paperWidth == .mm80) ? "      " : "    "
        let boardLine = "   |   |   "
        let ruleLine = "---+---+---"
        let checkLine = "[ ]X [ ]O [ ]="
        let title: String
        let subtitle: String
        let matchWord: String
        let drawLabel: String
        let hintLines: [String]
        let solutionLines: [String]

        switch language {
        case .english:
            title = "TIC-TAC-TOE"
            switch difficulty {
            case .easy: subtitle = "6-Pack - Classic Sheet"
            case .medium: subtitle = "6-Pack - Best of 6"
            case .hard: subtitle = "6-Pack - Speed (10s/turn)"
            }
            matchWord = "GAME"
            drawLabel = " DRAW "
            hintLines = [
                "3 in a row wins (H / V / Diag).",
                "Tick winner below each board."
            ]
            solutionLines = [
                "Winning lines:",
                "1-2-3  4-5-6  7-8-9",
                "1-4-7  2-5-8  3-6-9",
                "1-5-9  3-5-7"
            ]
        case .german:
            title = "TIC-TAC-TOE"
            switch difficulty {
            case .easy: subtitle = "6er-Pack - Klassik"
            case .medium: subtitle = "6er-Pack - Best of 6"
            case .hard: subtitle = "6er-Pack - Blitz (10s/Zug)"
            }
            matchWord = "SPIEL"
            drawLabel = "REMIS "
            hintLines = [
                "3 in einer Reihe gewinnt.",
                "Sieger unter dem Feld ankreuzen."
            ]
            solutionLines = [
                "Gewinnreihen:",
                "1-2-3  4-5-6  7-8-9",
                "1-4-7  2-5-8  3-6-9",
                "1-5-9  3-5-7"
            ]
        case .russian:
            title = "КРЕСТИКИ-НОЛИКИ"
            switch difficulty {
            case .easy: subtitle = "6 игр - Классика"
            case .medium: subtitle = "6 игр - Турнир"
            case .hard: subtitle = "6 игр - Блиц (10с/ход)"
            }
            matchWord = "ИГРА"
            drawLabel = "НИЧЬЯ "
            hintLines = [
                "3 в ряд приносят победу.",
                "Отметьте итог под каждым полем."
            ]
            solutionLines = [
                "Победные линии:",
                "1-2-3  4-5-6  7-8-9",
                "1-4-7  2-5-8  3-6-9",
                "1-5-9  3-5-7"
            ]
        }

        var puzzleLines: [String] = []
        for pair in 0..<3 {
            let leftNum = pair * 2 + 1
            let rightNum = pair * 2 + 2
            let leftHeader = centerPad("\(matchWord) \(leftNum)", width: 11)
            let rightHeader = centerPad("\(matchWord) \(rightNum)", width: 11)
            puzzleLines.append("\(leftHeader)\(gap)\(rightHeader)")
            puzzleLines.append("\(boardLine)\(gap)\(boardLine)")
            puzzleLines.append("\(ruleLine)\(gap)\(ruleLine)")
            puzzleLines.append("\(boardLine)\(gap)\(boardLine)")
            puzzleLines.append("\(ruleLine)\(gap)\(ruleLine)")
            puzzleLines.append("\(boardLine)\(gap)\(boardLine)")
            puzzleLines.append("\(checkLine) \(paperWidth == .mm80 ? "  " : "")\(checkLine)")
            if pair < 2 {
                puzzleLines.append("")
            }
        }

        puzzleLines.append("")
        let tallyBorder = "+--------+--------+--------+"
        puzzleLines.append(tallyBorder)
        puzzleLines.append("|   X    |   O    | \(drawLabel) |")
        puzzleLines.append("|  [  ]  |  [  ]  |  [  ]  |")
        puzzleLines.append(tallyBorder)

        return GeneratedPuzzle(
            kind: .ticTacToe,
            title: title,
            subtitle: subtitle,
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func centerPad(_ text: String, width: Int) -> String {
        guard text.count < width else { return String(text.prefix(width)) }
        let total = width - text.count
        let left = total / 2
        let right = total - left
        return String(repeating: " ", count: left) + text + String(repeating: " ", count: right)
    }

    // MARK: - Cryptogram

    private struct CryptogramQuote {
        let text: String
        let author: String
    }

    private static func generateCryptogram(
        difficulty: PuzzleDifficulty,
        paperWidth: PaperWidth,
        seed: UInt64,
        language: AppLanguage,
        rng: inout SplitMix64
    ) -> GeneratedPuzzle {
        let quotes = cryptogramQuotes(for: language)
        let chosen = quotes[rng.nextInt(upperBound: quotes.count)]
        let alphabet = fillerAlphabet(for: language)
        let alphabetSet = Set(alphabet)

        // Sattolo's algorithm guarantees a derangement: no letter ever encrypts to itself.
        var cipherAlphabet = alphabet
        if cipherAlphabet.count > 1 {
            for i in stride(from: cipherAlphabet.count - 1, through: 1, by: -1) {
                let j = rng.nextInt(upperBound: i)
                cipherAlphabet.swapAt(i, j)
            }
        }

        var encodeMap: [Character: Character] = [:]
        var decodeMap: [Character: Character] = [:]
        for idx in 0..<alphabet.count {
            let plain = alphabet[idx]
            let cipher = cipherAlphabet[idx]
            encodeMap[plain] = cipher
            decodeMap[cipher] = plain
        }

        let normalizedPlain = normalizeCryptogramText(chosen.text, language: language)
        let cipherText = String(normalizedPlain.map { ch in
            encodeMap[ch] ?? ch
        })

        let maxCols = paperWidth.charactersPerLineFontA
        let wrappedCipher = TextLayoutEngine.wrap(cipherText, maxColumns: maxCols)

        var puzzleLines: [String] = []
        for line in wrappedCipher {
            let writeInLine = String(line.map { ch in
                alphabetSet.contains(ch) ? "_" : ch
            })
            puzzleLines.append(writeInLine)
            puzzleLines.append(line)
            puzzleLines.append("")
        }
        puzzleLines.append("- \(chosen.author)")

        // Collect unique cipher letters used in the quote, sorted alphabetically.
        let usedCipher = Array(Set(cipherText.filter { alphabetSet.contains($0) })).sorted()

        let revealCount: Int
        switch difficulty {
        case .easy: revealCount = 4
        case .medium: revealCount = 2
        case .hard: revealCount = 0
        }
        var revealOrder = usedCipher
        rng.shuffle(&revealOrder)
        let revealed = Set(revealOrder.prefix(min(revealCount, revealOrder.count)))

        let title: String
        let subtitle: String
        let cluePrefix: String
        let mapCipherPrefix: String
        let mapPlainPrefix: String
        let keyHeader: String
        let introHint: String
        let diffName = difficulty.displayName(for: language)

        switch language {
        case .english:
            title = "CRYPTOGRAM"
            subtitle = "\(diffName) - Cipher Quote"
            cluePrefix = "Clues: "
            mapCipherPrefix = "C: "
            mapPlainPrefix = "P: "
            keyHeader = "Key:"
            introHint = "Each letter replaces another."
        case .german:
            title = "KRYPTOGRAMM"
            subtitle = "\(diffName) - Geheimzitat"
            cluePrefix = "Tipps: "
            mapCipherPrefix = "G: "
            mapPlainPrefix = "K: "
            keyHeader = "Schlüssel:"
            introHint = "Jeder Buchstabe steht für einen anderen."
        case .russian:
            title = "КРИПТОГРАММА"
            subtitle = "\(diffName) - Шифроцитата"
            cluePrefix = "Подск.: "
            mapCipherPrefix = "Ш: "
            mapPlainPrefix = "Б: "
            keyHeader = "Ключ:"
            introHint = "Каждая буква заменяет другую."
        }

        var hintLines = TextLayoutEngine.wrap(introHint, maxColumns: maxCols)
        if !revealed.isEmpty {
            let clueStr = usedCipher
                .filter { revealed.contains($0) }
                .compactMap { c in decodeMap[c].map { "\(c)=\($0)" } }
                .joined(separator: "  ")
            hintLines.append(contentsOf: TextLayoutEngine.wrap(cluePrefix + clueStr, maxColumns: maxCols))
        }

        // Compact scratch mapping rows matching paper width.
        let chunkWidth = (paperWidth == .mm80) ? 14 : 10
        for start in stride(from: 0, to: usedCipher.count, by: chunkWidth) {
            let chunk = Array(usedCipher[start..<min(start + chunkWidth, usedCipher.count)])
            let cRow = mapCipherPrefix + chunk.map(String.init).joined(separator: " ")
            let pRow = mapPlainPrefix + chunk.map { c in
                revealed.contains(c) ? String(decodeMap[c] ?? "_") : "_"
            }.joined(separator: " ")
            hintLines.append(cRow)
            hintLines.append(pRow)
        }

        var solutionLines = TextLayoutEngine.wrap(normalizedPlain, maxColumns: maxCols)
        solutionLines.append("- \(chosen.author)")
        let fullKey = usedCipher
            .compactMap { c in decodeMap[c].map { "\(c)=\($0)" } }
            .joined(separator: " ")
        solutionLines.append("")
        solutionLines.append(keyHeader)
        solutionLines.append(contentsOf: TextLayoutEngine.wrap(fullKey, maxColumns: maxCols))

        return GeneratedPuzzle(
            kind: .cryptogram,
            title: title,
            subtitle: subtitle,
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func normalizeCryptogramText(_ text: String, language: AppLanguage) -> String {
        switch language {
        case .english:
            return text.uppercased()
        case .german:
            return text
                .replacingOccurrences(of: "ß", with: "SS")
                .replacingOccurrences(of: "ẞ", with: "SS")
                .uppercased()
        case .russian:
            return text.uppercased()
                .replacingOccurrences(of: "Ё", with: "Е")
        }
    }

    private static func cryptogramQuotes(for language: AppLanguage) -> [CryptogramQuote] {
        switch language {
        case .english:
            return [
                CryptogramQuote(text: "SMALL STEPS PRINTED DAILY BUILD GREAT HABITS.", author: "GlassPrint"),
                CryptogramQuote(text: "CURIOSITY IS THE SPARK BEHIND EVERY GOOD IDEA.", author: "Studio Note"),
                CryptogramQuote(text: "FIRST COFFEE, THEN EVERYTHING ELSE ON THE LIST.", author: "Morning Desk"),
                CryptogramQuote(text: "SIMPLE TOOLS LAST LONGER THAN COMPLEX PLANS.", author: "Craft Log"),
                CryptogramQuote(text: "PAPER NEVER RUNS OUT OF BATTERY AT MIDNIGHT.", author: "Analog Club"),
                CryptogramQuote(text: "KINDNESS COSTS NOTHING AND TRAVELS VERY FAR.", author: "Daily Slip"),
                CryptogramQuote(text: "DONE IS BETTER THAN PERFECT ON A BUSY TUESDAY.", author: "Desk Motto"),
                CryptogramQuote(text: "GOOD QUESTIONS OPEN DOORS THAT ANSWERS MISS.", author: "Notebook"),
                CryptogramQuote(text: "PATIENCE AND PRACTICE TURN HARD INTO HABIT.", author: "Maker Rule"),
                CryptogramQuote(text: "WRITE IT DOWN AND FREE YOUR MIND TO THINK.", author: "Receipt Wisdom"),
                CryptogramQuote(text: "EVERY LONG JOURNEY BEGINS WITH ONE CLEAR STEP.", author: "Traveler"),
                CryptogramQuote(text: "ORDER BRINGS CALM TO A CROWDED WORKBENCH.", author: "Workshop")
            ]
        case .german:
            return [
                CryptogramQuote(text: "KLEINE SCHRITTE JEDEN TAG FÜHREN ZUM ZIEL.", author: "GlassPrint"),
                CryptogramQuote(text: "ERST KAFFEE, DANN DIE GROSSE AUFGABENLISTE.", author: "Morgennotiz"),
                CryptogramQuote(text: "NEUGIER IST DER FUNKE FÜR GUTE IDEEN.", author: "Werkstatt"),
                CryptogramQuote(text: "PAPIER HAT IMMER GENUG AKKU FÜR NOTIZEN.", author: "Analog-Club"),
                CryptogramQuote(text: "EINFACHE WERKZEUGE HALTEN AM LÄNGSTEN.", author: "Handwerk"),
                CryptogramQuote(text: "WER AUFHÖRT ZU FRAGEN, LERNT NICHTS NEUES.", author: "Notizbuch"),
                CryptogramQuote(text: "GEDULD UND ÜBUNG MACHEN DEN MEISTER.", author: "Sprichwort"),
                CryptogramQuote(text: "ORDNUNG SCHAFFT RUHE AM VOLLEN SCHREIBTISCH.", author: "Büroalltag"),
                CryptogramQuote(text: "FREUNDLICHKEIT KOSTET NICHTS UND WIRKT WEIT.", author: "Tageszettel"),
                CryptogramQuote(text: "JEDE REISE BEGINNT MIT DEM ERSTEN SCHRITT.", author: "Reiseblatt"),
                CryptogramQuote(text: "GUTE PLANUNG SPART ZEIT UND NERVEN.", author: "Praxisregel"),
                CryptogramQuote(text: "AUFSCHREIBEN MACHT DEN KOPF SOFORT FREI.", author: "Bon-Weisheit")
            ]
        case .russian:
            return [
                CryptogramQuote(text: "МАЛЕНЬКИЕ ШАГИ КАЖДЫЙ ДЕНЬ ВЕДУТ К ЦЕЛИ.", author: "GlassPrint"),
                CryptogramQuote(text: "СНАЧАЛА КОФЕ, ПОТОМ ВСЕ ОСТАЛЬНЫЕ ДЕЛА.", author: "Утренняя заметка"),
                CryptogramQuote(text: "БУМАГА НИКОГДА НЕ РАЗРЯДИТСЯ В ПОЛНОЧЬ.", author: "Клуб бумаги"),
                CryptogramQuote(text: "ЛЮБОПЫТСТВО РОЖДАЕТ САМЫЕ ЛУЧШИЕ ИДЕИ.", author: "Блокнот"),
                CryptogramQuote(text: "ПРОСТЫЕ ВЕЩИ СЛУЖАТ ДОЛЬШЕ СЛОЖНЫХ ПЛАНОВ.", author: "Мастерская"),
                CryptogramQuote(text: "ТЕРПЕНИЕ И ТРУД ВСЕ ПЕРЕТРУТ.", author: "Пословица"),
                CryptogramQuote(text: "ЗАПИШИ МЫСЛЬ, И ГОЛОВА СТАНЕТ СВОБОДНЕЕ.", author: "Чек мудрости"),
                CryptogramQuote(text: "ДОБРОТА НИЧЕГО НЕ СТОИТ, НО ЦЕНИТСЯ ВЫСОКО.", author: "Записка дня"),
                CryptogramQuote(text: "ЛЮБОЙ БОЛЬШОЙ ПУТЬ НАЧИНАЕТСЯ С ПЕРВОГО ШАГА.", author: "Путник"),
                CryptogramQuote(text: "ПОРЯДОК НА СТОЛЕ ПРИНОСИТ ПОРЯДОК В МЫСЛЯХ.", author: "Рабочий стол"),
                CryptogramQuote(text: "ХОРОШИЙ ВОПРОС ВАЖНЕЕ БЫСТРОГО ОТВЕТА.", author: "Дневник"),
                CryptogramQuote(text: "ПРАКТИКА ПРЕВРАЩАЕТ СЛОЖНОЕ В ПРИВЫЧНОЕ.", author: "Правило")
            ]
        }
    }
}
