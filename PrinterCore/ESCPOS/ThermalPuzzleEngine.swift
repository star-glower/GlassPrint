import Foundation

/// Printable thermal puzzle categories supported by ``ThermalPuzzleEngine``.
public enum PuzzleKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case sudoku4x4
    case sudoku9x9
    case maze
    case wordSearch

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sudoku4x4: "Sudoku 4×4"
        case .sudoku9x9: "Sudoku 9×9"
        case .maze: "Maze"
        case .wordSearch: "Word Search"
        }
    }

    public var systemImage: String {
        switch self {
        case .sudoku4x4: "square.grid.2x2"
        case .sudoku9x9: "square.grid.3x3"
        case .maze: "point.topleft.down.to.point.bottomright.curvepath"
        case .wordSearch: "text.magnifyingglass"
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
        switch self {
        case .easy: "Easy"
        case .medium: "Medium"
        case .hard: "Hard"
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
        switch self {
        case .coffee: "Coffee"
        case .tech: "Tech"
        case .travel: "Travel"
        case .kitchen: "Kitchen"
        case .animals: "Animals"
        }
    }

    public var words: [String] {
        switch self {
        case .coffee:
            ["ESPRESSO", "LATTE", "MOCHA", "ROAST", "CREMA", "AROMA", "BREW", "BEAN", "STEAM", "FOAM", "DRIP", "MUG"]
        case .tech:
            ["SWIFT", "PIXEL", "CLOUD", "CACHE", "KERNEL", "TOKEN", "DEBUG", "ARRAY", "STACK", "FIBER", "CODE", "BYTE"]
        case .travel:
            ["PASSPORT", "COMPASS", "TICKET", "ISLAND", "HARBOR", "ROUTE", "ATLAS", "CABIN", "TRAIN", "HOTEL", "MAP", "JET"]
        case .kitchen:
            ["WHISK", "SKILLET", "PEPPER", "SAUCE", "PASTA", "OVEN", "KNIFE", "LADLE", "SPICE", "APRON", "BAKE", "SIMMER"]
        case .animals:
            ["PANTHER", "FALCON", "OTTER", "BADGER", "TIGER", "ZEBRA", "KOALA", "RAVEN", "WHALE", "LLAMA", "WOLF", "FOX"]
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
        seed: UInt64 = UInt64.random(in: 1...UInt64.max)
    ) -> GeneratedPuzzle {
        var rng = SplitMix64(seed: seed)
        switch kind {
        case .sudoku4x4:
            return generateSudoku4x4(difficulty: difficulty, seed: seed, rng: &rng)
        case .sudoku9x9:
            return generateSudoku9x9(difficulty: difficulty, paperWidth: paperWidth, seed: seed, rng: &rng)
        case .maze:
            return generateMaze(difficulty: difficulty, paperWidth: paperWidth, seed: seed, rng: &rng)
        case .wordSearch:
            return generateWordSearch(
                difficulty: difficulty,
                theme: theme,
                customWords: customWords,
                paperWidth: paperWidth,
                seed: seed,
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
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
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
            builder.font(.fontB)
            builder.line("Seed #\(puzzle.seed)", wrap: false)
            builder.font(.fontA)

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
                builder.line("--- ANSWER KEY ---", wrap: false)
                builder.bold(false)
                builder.feed(lines: 1)
                for line in puzzle.solutionLines {
                    builder.line(line, wrap: false)
                }
            }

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
            precondition(upperBound > 0)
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

        return GeneratedPuzzle(
            kind: .sudoku4x4,
            title: "SUDOKU 4x4",
            subtitle: "\(difficulty.displayName) - Mini Grid",
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: [
                "Each row, col & 2x2 box: 1-4.",
                "Clues: \(clues)/16  |  Blanks: \(removeCount)"
            ],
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

        return GeneratedPuzzle(
            kind: .sudoku9x9,
            title: "SUDOKU 9x9",
            subtitle: "\(difficulty.displayName) - Classic Grid",
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: [
                "Each row, col & 3x3 box: 1-9.",
                "Clues: \(clues)/81  |  Blanks: \(removeCount)"
            ],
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

        return GeneratedPuzzle(
            kind: .maze,
            title: "THERMAL MAZE",
            subtitle: "\(difficulty.displayName) - \(cols)x\(rows) Cells",
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: [
                "Find the path from S to E.",
                "Shortest path: \(max(0, pathSteps - 1)) moves"
            ],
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
        rng: inout SplitMix64
    ) -> GeneratedPuzzle {
        let size = (paperWidth == .mm80) ? 12 : 10
        let sanitizedCustom = sanitizeWords(customWords, maxLength: size)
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

        var candidatePool = usingCustom ? sanitizedCustom : sanitizeWords(theme.words, maxLength: size)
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

        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var puzzleGrid = [[Character]](repeating: [Character](repeating: "A", count: size), count: size)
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
        let directionLabel: String
        switch difficulty {
        case .easy: directionLabel = "Across/Down"
        case .medium: directionLabel = "Across/Down/Diag"
        case .hard: directionLabel = "All 8 Directions"
        }

        var hintLines: [String] = ["Find \(sortedBank.count) words (\(directionLabel)):"]
        let bankText = sortedBank.joined(separator: "  ")
        hintLines.append(contentsOf: TextLayoutEngine.wrap(bankText, maxColumns: maxCols))

        let subtitleTheme = usingCustom ? "Custom List" : theme.displayName
        return GeneratedPuzzle(
            kind: .wordSearch,
            title: "WORD SEARCH",
            subtitle: "\(subtitleTheme) - \(difficulty.displayName)",
            seed: seed,
            puzzleLines: puzzleLines,
            hintLines: hintLines,
            solutionLines: solutionLines
        )
    }

    private static func sanitizeWords(_ rawWords: [String], maxLength: Int) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in rawWords {
            let cleaned = String(
                raw.uppercased().unicodeScalars.filter { scalar in
                    scalar.value >= 0x41 && scalar.value <= 0x5A // ASCII A-Z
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
}
