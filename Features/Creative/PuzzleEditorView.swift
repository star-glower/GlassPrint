import SwiftUI

/// Composer view for generating printable thermal puzzles (Sudoku, Maze, and Word Search).
public struct PuzzleEditorView: View {
    @Binding private var model: PuzzleEditorModel
    private let paperWidth: PaperWidth

    @State private var refreshCounter: Int = 0
    @State private var lastObservedKey: RegenerationKey?
    @State private var pendingRandomSeed: UInt64?
    @State private var isGenerating: Bool = false
    @FocusState private var isCustomWordsFocused: Bool

    public init(model: Binding<PuzzleEditorModel>, paperWidth: PaperWidth) {
        self._model = model
        self.paperWidth = paperWidth
    }

    private struct RegenerationKey: Equatable, Sendable {
        let kind: PuzzleKind
        let difficulty: PuzzleDifficulty
        let theme: WordSearchTheme
        let customWordsText: String
        let paperWidth: PaperWidth
        let refreshCounter: Int
    }

    private var regenerationKey: RegenerationKey {
        RegenerationKey(
            kind: model.kind,
            difficulty: model.difficulty,
            theme: model.theme,
            customWordsText: model.customWordsText,
            paperWidth: paperWidth,
            refreshCounter: refreshCounter
        )
    }

    private var parsedCustomWords: [String] {
        model.customWordsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var puzzleStats: (maxColumns: Int, limitColumns: Int, lineCount: Int, fitsPaper: Bool) {
        let puzzle = model.currentPuzzle
        let includedLines = puzzle.puzzleLines
            + puzzle.hintLines
            + (model.includeSolution ? puzzle.solutionLines : [])
        let maxColumns = includedLines.map(\.count).max() ?? 0
        let limitColumns = paperWidth.charactersPerLineFontA
        return (
            maxColumns: maxColumns,
            limitColumns: limitColumns,
            lineCount: includedLines.count,
            fitsPaper: maxColumns <= limitColumns
        )
    }

    private var formattedSeedID: String {
        let shortSeed = UInt32(truncatingIfNeeded: model.currentPuzzle.seed)
        return String(format: "#%08X", shortSeed)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            puzzleKindCard
            difficultyCard

            if model.kind == .wordSearch {
                wordSearchOptionsCard
            }

            outputOptionsCard
            generateAndStatsCard
        }
        .task(id: regenerationKey) {
            await handleRegeneration(for: regenerationKey)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    isCustomWordsFocused = false
                }
                .fontWeight(.semibold)
            }
        }
    }

    // MARK: - Puzzle Kind Card

    private var puzzleKindCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Puzzle Type")
                .font(.subheadline.weight(.semibold))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PuzzleKind.allCases) { kind in
                        let isSelected = model.kind == kind
                        Button {
                            guard model.kind != kind else { return }
                            HapticEngine.impactLight()
                            isCustomWordsFocused = false
                            model.kind = kind
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: kind.systemImage)
                                    .font(.caption.weight(.semibold))
                                Text(kind.displayName)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemFill))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.08),
                                        lineWidth: isSelected ? 1.4 : 0.75
                                    )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Difficulty Card

    private var difficultyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Difficulty")
                .font(.subheadline.weight(.semibold))

            Picker("Difficulty", selection: $model.difficulty) {
                ForEach(PuzzleDifficulty.allCases) { difficulty in
                    Text(difficulty.displayName).tag(difficulty)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: model.difficulty) { _, _ in
                HapticEngine.impactLight()
            }

            Text(difficultyHint)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Word Search Options Card

    private var wordSearchOptionsCard: some View {
        let customWords = parsedCustomWords

        return VStack(alignment: .leading, spacing: 12) {
            Label("Word Search Options", systemImage: "text.magnifyingglass")
                .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Theme")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if !customWords.isEmpty {
                        Text("Overridden by custom words")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(model.theme.words.count) words")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(WordSearchTheme.allCases) { theme in
                            let isSelected = model.theme == theme
                            Button {
                                guard model.theme != theme else { return }
                                HapticEngine.impactLight()
                                model.theme = theme
                            } label: {
                                Text(theme.displayName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule()
                                            .fill(
                                                isSelected
                                                    ? Color.accentColor.opacity(0.14)
                                                    : Color(.tertiarySystemFill)
                                            )
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(
                                                isSelected
                                                    ? Color.accentColor.opacity(0.75)
                                                    : Color.primary.opacity(0.08),
                                                lineWidth: isSelected ? 1.3 : 0.75
                                            )
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .opacity(customWords.isEmpty ? 1.0 : 0.6)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Custom Words (Optional)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField("e.g. ESPRESSO, LATTE, MOCHA", text: $model.customWordsText)
                        .textFieldStyle(.plain)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($isCustomWordsFocused)
                        .onSubmit {
                            isCustomWordsFocused = false
                        }

                    if !model.customWordsText.isEmpty {
                        Button {
                            HapticEngine.impactLight()
                            model.customWordsText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear custom words")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemFill))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isCustomWordsFocused ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                            lineWidth: isCustomWordsFocused ? 1.25 : 0.75
                        )
                )

                Text(
                    customWords.isEmpty
                        ? "Comma-separated. Leave blank to use the \(model.theme.displayName) word list."
                        : "\(customWords.count) custom \(customWords.count == 1 ? "word" : "words") parsed. Letters are uppercased A–Z automatically."
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Output Options Card

    private var outputOptionsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $model.includeSolution) {
                Label("Include Answer Key", systemImage: "key")
                    .font(.subheadline.weight(.medium))
            }
            .tint(.accentColor)
            .onChange(of: model.includeSolution) { _, _ in
                HapticEngine.impactLight()
            }

            Text("Prints a tear-off answer key section below the puzzle.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Generate Button & Stats Card

    private var generateAndStatsCard: some View {
        let stats = puzzleStats

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                generateNewRandomPuzzle()
            } label: {
                HStack(spacing: 8) {
                    if isGenerating {
                        ProgressView()
                            .tint(.white)
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.bold))
                    }
                    Text(isGenerating ? "Generating Puzzle..." : "Generate New Puzzle")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor)
                )
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Generates a fresh puzzle using a new random seed")

            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    Image(systemName: "number")
                        .font(.caption2)
                    Text(formattedSeedID)
                        .font(.caption2.monospaced())
                }
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Seed \(model.currentPuzzle.seed)")

                Text("·")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                HStack(spacing: 3) {
                    Image(systemName: stats.fitsPaper ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(stats.fitsPaper ? .green : .orange)
                    Text("\(stats.maxColumns)/\(stats.limitColumns) cols (\(paperWidth.millimeterWidth)mm)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(stats.fitsPaper ? Color.secondary : Color.orange)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text("\(stats.lineCount) lines")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 2)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Helpers

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.tertiarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    private var difficultyHint: String {
        switch (model.kind, model.difficulty) {
        case (.sudoku4x4, .easy):
            return "Quick 4×4 warm-up with 5 open cells."
        case (.sudoku4x4, .medium):
            return "Balanced 4×4 grid with 7 open cells."
        case (.sudoku4x4, .hard):
            return "Tricky 4×4 grid with 9 open cells."
        case (.sudoku9x9, .easy):
            return "Relaxed 9×9 board with 34 open cells."
        case (.sudoku9x9, .medium):
            return "Classic 9×9 thermal Sudoku with 46 open cells."
        case (.sudoku9x9, .hard):
            return "Challenging 9×9 grid with 54 open cells."
        case (.maze, .easy):
            return "Shorter winding path from S to E."
        case (.maze, .medium):
            return "Balanced twisty corridors sized for \(paperWidth.millimeterWidth)mm paper."
        case (.maze, .hard):
            return "Denser branching maze with extra dead ends."
        case (.wordSearch, .easy):
            return "Words hidden across and down."
        case (.wordSearch, .medium):
            return "Words hidden across, down, and diagonally."
        case (.wordSearch, .hard):
            return "Words hidden in all 8 directions."
        }
    }

    private func generateNewRandomPuzzle() {
        HapticEngine.impactMedium()
        var nextSeed: UInt64
        repeat {
            nextSeed = UInt64.random(in: 1...UInt64.max)
        } while nextSeed == model.currentPuzzle.seed
        pendingRandomSeed = nextSeed
        refreshCounter &+= 1
    }

    @MainActor
    private func handleRegeneration(for key: RegenerationKey) async {
        let previousKey = lastObservedKey

        if previousKey == nil {
            lastObservedKey = key
            let current = model.currentPuzzle
            let exceedsWidth = puzzleStats.maxColumns > key.paperWidth.charactersPerLineFontA
            let needsInitialBuild = current.puzzleLines.isEmpty
                || current.kind != key.kind
                || current.seed == 0
                || exceedsWidth
            guard needsInitialBuild else { return }
        } else {
            let isTypingOnly = previousKey?.customWordsText != key.customWordsText
                && previousKey?.kind == key.kind
                && previousKey?.difficulty == key.difficulty
                && previousKey?.theme == key.theme
                && previousKey?.paperWidth == key.paperWidth
                && previousKey?.refreshCounter == key.refreshCounter

            if isTypingOnly && !key.customWordsText.isEmpty {
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled else { return }
            }

            lastObservedKey = key
        }

        let explicitSeed = pendingRandomSeed
        pendingRandomSeed = nil
        let seedToUse = explicitSeed ?? (model.currentPuzzle.seed == 0 ? UInt64.random(in: 1...UInt64.max) : model.currentPuzzle.seed)
        let customWords = parsedCustomWords

        isGenerating = true
        defer {
            if !Task.isCancelled {
                isGenerating = false
            }
        }

        let generated = await Task.detached(priority: .userInitiated) {
            ThermalPuzzleEngine.generate(
                kind: key.kind,
                difficulty: key.difficulty,
                theme: key.theme,
                customWords: customWords,
                paperWidth: key.paperWidth,
                seed: seedToUse
            )
        }.value

        guard !Task.isCancelled else { return }
        model.currentPuzzle = generated
    }
}
