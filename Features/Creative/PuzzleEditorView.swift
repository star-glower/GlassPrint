import SwiftUI

/// Composer view for generating printable thermal puzzles (Sudoku, Maze, and Word Search).
public struct PuzzleEditorView: View {
    @Environment(\.appLanguage) private var lang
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
        let language: AppLanguage
        let refreshCounter: Int
    }

    private var regenerationKey: RegenerationKey {
        RegenerationKey(
            kind: model.kind,
            difficulty: model.difficulty,
            theme: model.theme,
            customWordsText: model.customWordsText,
            paperWidth: paperWidth,
            language: lang,
            refreshCounter: refreshCounter
        )
    }

    private var parsedCustomWords: [String] {
        model.customWordsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var showsAnswerKeyOption: Bool {
        switch model.kind {
        case .sudoku4x4, .sudoku9x9, .maze, .wordSearch, .battleship, .cryptogram:
            return true
        case .dotsAndBoxes, .ticTacToe:
            return false
        }
    }

    private var puzzleStats: (maxColumns: Int, limitColumns: Int, lineCount: Int, fitsPaper: Bool) {
        let puzzle = model.currentPuzzle
        let includedLines = puzzle.puzzleLines
            + puzzle.hintLines
            + ((showsAnswerKeyOption && model.includeSolution) ? puzzle.solutionLines : [])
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

            if showsAnswerKeyOption {
                outputOptionsCard
            }
            generateAndStatsCard
        }
        .task(id: regenerationKey) {
            await handleRegeneration(for: regenerationKey)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(L10n.t(.done, lang)) {
                    isCustomWordsFocused = false
                }
                .fontWeight(.semibold)
            }
        }
    }

    // MARK: - Puzzle Kind Card

    private var puzzleKindCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(
                L10n.pick(
                    en: "Puzzle Type",
                    de: "Rätseltyp",
                    ru: "Тип головоломки",
                    language: lang
                )
            )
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
                                Text(kind.displayName(for: lang))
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
        let pickerTitle = L10n.pick(
            en: "Difficulty",
            de: "Schwierigkeit",
            ru: "Сложность",
            language: lang
        )

        return VStack(alignment: .leading, spacing: 8) {
            Text(pickerTitle)
                .font(.subheadline.weight(.semibold))

            Picker(pickerTitle, selection: $model.difficulty) {
                ForEach(PuzzleDifficulty.allCases) { difficulty in
                    Text(difficulty.displayName(for: lang)).tag(difficulty)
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
        let themeWordCount = model.theme.words(for: lang).count

        return VStack(alignment: .leading, spacing: 12) {
            Label(
                L10n.pick(
                    en: "Word Search Options",
                    de: "Wortsuch-Optionen",
                    ru: "Настройки поиска слов",
                    language: lang
                ),
                systemImage: "text.magnifyingglass"
            )
            .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(
                        L10n.pick(
                            en: "Theme",
                            de: "Thema",
                            ru: "Тема",
                            language: lang
                        )
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                    Spacer()

                    if !customWords.isEmpty {
                        Text(
                            L10n.pick(
                                en: "Overridden by custom words",
                                de: "Durch eigene Wörter ersetzt",
                                ru: "Заменено своими словами",
                                language: lang
                            )
                        )
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    } else {
                        Text(wordCountCaption(themeWordCount))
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
                                Text(theme.displayName(for: lang))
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
                Text(
                    L10n.pick(
                        en: "Custom Words (Optional)",
                        de: "Eigene Wörter (optional)",
                        ru: "Свои слова (необязательно)",
                        language: lang
                    )
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField(
                        L10n.pick(
                            en: "e.g. ESPRESSO, LATTE, MOCHA",
                            de: "z. B. KAFFEE, KÜCHE, BÄCKER",
                            ru: "напр. КОФЕ, ЛАТТЕ, МОККО",
                            language: lang
                        ),
                        text: $model.customWordsText
                    )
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
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Clear custom words",
                                de: "Eigene Wörter löschen",
                                ru: "Очистить свои слова",
                                language: lang
                            )
                        )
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

                Text(customWordsHelperCaption(count: customWords.count))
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
                Label(answerKeyToggleTitle, systemImage: "key")
                    .font(.subheadline.weight(.medium))
            }
            .tint(.accentColor)
            .onChange(of: model.includeSolution) { _, _ in
                HapticEngine.impactLight()
            }

            Text(answerKeyToggleCaption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    private var answerKeyToggleTitle: String {
        switch model.kind {
        case .battleship:
            return L10n.pick(
                en: "Show Fleet Key",
                de: "Flottenlösung beifügen",
                ru: "Показать схему флота",
                language: lang
            )
        case .cryptogram:
            return L10n.pick(
                en: "Show Decoded Solution",
                de: "Klartext-Lösung beifügen",
                ru: "Показать расшифровку",
                language: lang
            )
        case .sudoku4x4, .sudoku9x9, .maze, .wordSearch, .dotsAndBoxes, .ticTacToe:
            return L10n.pick(
                en: "Include Answer Key",
                de: "Lösung beifügen",
                ru: "Добавить ответы",
                language: lang
            )
        }
    }

    private var answerKeyToggleCaption: String {
        switch model.kind {
        case .battleship:
            return L10n.pick(
                en: "Prints both players' ship coordinates below the tear-off sheet.",
                de: "Druckt die Schiffskoordinaten beider Spieler unter dem Spielblatt.",
                ru: "Печатает координаты кораблей обоих игроков под листом игры.",
                language: lang
            )
        case .cryptogram:
            return L10n.pick(
                en: "Prints the decoded quote and cipher key below the puzzle.",
                de: "Druckt das gelöste Zitat und den Schlüssel unter dem Rätsel.",
                ru: "Печатает расшифрованную цитату и ключ шифра под головоломкой.",
                language: lang
            )
        case .sudoku4x4, .sudoku9x9, .maze, .wordSearch, .dotsAndBoxes, .ticTacToe:
            return L10n.pick(
                en: "Prints a tear-off answer key section below the puzzle.",
                de: "Druckt einen abtrennbaren Lösungsteil unter dem Rätsel.",
                ru: "Печатает отрывной блок ответов под головоломкой.",
                language: lang
            )
        }
    }

    // MARK: - Generate Button & Stats Card

    private var generateAndStatsCard: some View {
        let stats = puzzleStats
        let widthUnit = L10n.pick(en: "mm", de: "mm", ru: "мм", language: lang)
        let columnsUnit = L10n.pick(en: "cols", de: "Sp.", ru: "ст.", language: lang)
        let linesText = linesCountCaption(stats.lineCount)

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
                    Text(
                        isGenerating
                            ? L10n.pick(
                                en: "Generating Puzzle...",
                                de: "Rätsel wird erstellt…",
                                ru: "Создание…",
                                language: lang
                            )
                            : L10n.pick(
                                en: "Generate New Puzzle",
                                de: "Neues Rätsel erstellen",
                                ru: "Новая головоломка",
                                language: lang
                            )
                    )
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
            .accessibilityHint(
                L10n.pick(
                    en: "Generates a fresh puzzle using a new random seed",
                    de: "Erstellt ein neues Rätsel mit einer neuen Zufallszahl",
                    ru: "Создаёт новую головоломку со случайным номером",
                    language: lang
                )
            )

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
                .accessibilityLabel(
                    L10n.pick(
                        en: "Seed \(model.currentPuzzle.seed)",
                        de: "Seed \(model.currentPuzzle.seed)",
                        ru: "Сид \(model.currentPuzzle.seed)",
                        language: lang
                    )
                )

                Text("·")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                HStack(spacing: 3) {
                    Image(systemName: stats.fitsPaper ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(stats.fitsPaper ? .green : .orange)
                    Text("\(stats.maxColumns)/\(stats.limitColumns) \(columnsUnit) (\(paperWidth.millimeterWidth)\(widthUnit))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(stats.fitsPaper ? Color.secondary : Color.orange)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                Text(linesText)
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
        let mm = paperWidth.millimeterWidth
        switch (model.kind, model.difficulty) {
        case (.sudoku4x4, .easy):
            return L10n.pick(
                en: "Quick 4×4 warm-up with 5 open cells.",
                de: "Schnelles 4×4-Rätsel mit 5 leeren Feldern.",
                ru: "Лёгкое 4×4: 5 пустых клеток.",
                language: lang
            )
        case (.sudoku4x4, .medium):
            return L10n.pick(
                en: "Balanced 4×4 grid with 7 open cells.",
                de: "Ausgewogenes 4×4-Gitter mit 7 leeren Feldern.",
                ru: "Сбалансированное 4×4: 7 пустых клеток.",
                language: lang
            )
        case (.sudoku4x4, .hard):
            return L10n.pick(
                en: "Tricky 4×4 grid with 9 open cells.",
                de: "Kniffliges 4×4-Gitter mit 9 leeren Feldern.",
                ru: "Сложное 4×4: 9 пустых клеток.",
                language: lang
            )
        case (.sudoku9x9, .easy):
            return L10n.pick(
                en: "Relaxed 9×9 board with 34 open cells.",
                de: "Entspanntes 9×9-Feld mit 34 leeren Feldern.",
                ru: "Спокойное 9×9: 34 пустые клетки.",
                language: lang
            )
        case (.sudoku9x9, .medium):
            return L10n.pick(
                en: "Classic 9×9 thermal Sudoku with 46 open cells.",
                de: "Klassisches 9×9-Thermosudoku mit 46 leeren Feldern.",
                ru: "Классическое 9×9: 46 пустых клеток.",
                language: lang
            )
        case (.sudoku9x9, .hard):
            return L10n.pick(
                en: "Challenging 9×9 grid with 54 open cells.",
                de: "Anspruchsvolles 9×9-Feld mit 54 leeren Feldern.",
                ru: "Сложное 9×9: 54 пустые клетки.",
                language: lang
            )
        case (.maze, .easy):
            return L10n.pick(
                en: "Shorter winding path from S to E.",
                de: "Kürzerer Weg von S nach E.",
                ru: "Короткий путь от S к E.",
                language: lang
            )
        case (.maze, .medium):
            return L10n.pick(
                en: "Balanced twisty corridors sized for \(mm)mm paper.",
                de: "Ausgewogene Gänge, passend für \(mm)-mm-Papier.",
                ru: "Сбалансированный лабиринт для бумаги \(mm) мм.",
                language: lang
            )
        case (.maze, .hard):
            return L10n.pick(
                en: "Denser branching maze with extra dead ends.",
                de: "Dichter verzweigtes Labyrinth mit mehr Sackgassen.",
                ru: "Сложный лабиринт с большим числом тупиков.",
                language: lang
            )
        case (.wordSearch, .easy):
            return L10n.pick(
                en: "Words hidden across and down.",
                de: "Wörter waagerecht und senkrecht versteckt.",
                ru: "Слова по горизонтали и вертикали.",
                language: lang
            )
        case (.wordSearch, .medium):
            return L10n.pick(
                en: "Words hidden across, down, and diagonally.",
                de: "Wörter waagerecht, senkrecht und diagonal.",
                ru: "Слова по горизонтали, вертикали и диагонали.",
                language: lang
            )
        case (.wordSearch, .hard):
            return L10n.pick(
                en: "Words hidden in all 8 directions.",
                de: "Wörter in allen 8 Richtungen versteckt.",
                ru: "Слова во всех 8 направлениях.",
                language: lang
            )
        case (.battleship, .easy):
            return L10n.pick(
                en: "6×6 fleet & radar grids for 2 players (3 ships).",
                de: "6×6-Flotten- & Radargitter für 2 Spieler (3 Schiffe).",
                ru: "Поля 6×6 для 2 игроков (3 корабля).",
                language: lang
            )
        case (.battleship, .medium):
            return L10n.pick(
                en: "8×8 fleet & radar grids for 2 players (4 ships).",
                de: "8×8-Flotten- & Radargitter für 2 Spieler (4 Schiffe).",
                ru: "Поля 8×8 для 2 игроков (4 корабля).",
                language: lang
            )
        case (.battleship, .hard):
            return L10n.pick(
                en: "10×10 fleet & radar grids for 2 players (5 ships).",
                de: "10×10-Flotten- & Radargitter für 2 Spieler (5 Schiffe).",
                ru: "Поля 10×10 для 2 игроков (5 кораблей).",
                language: lang
            )
        case (.dotsAndBoxes, .easy):
            return L10n.pick(
                en: "Quick 4×4 box grid with 2-player scoreboard.",
                de: "Schnelles 4×4-Kästchengitter mit Punktestand.",
                ru: "Быстрое поле 4×4 со счётом двух игроков.",
                language: lang
            )
        case (.dotsAndBoxes, .medium):
            let size = paperWidth == .mm80 ? "6×6" : "5×5"
            return L10n.pick(
                en: "Balanced \(size) box grid sized for \(mm)mm paper.",
                de: "Ausgewogenes \(size)-Gitter für \(mm)-mm-Papier.",
                ru: "Сбалансированное поле \(size) для бумаги \(mm) мм.",
                language: lang
            )
        case (.dotsAndBoxes, .hard):
            let size = paperWidth == .mm80 ? "8×7" : "6×6"
            return L10n.pick(
                en: "Larger \(size) box grid for longer matches.",
                de: "Größeres \(size)-Gitter für längere Runden.",
                ru: "Большое поле \(size) для долгой партии.",
                language: lang
            )
        case (.ticTacToe, .easy):
            return L10n.pick(
                en: "6-pack classic sheet with winner checkboxes.",
                de: "6er-Blatt klassisch mit Sieger-Kästchen.",
                ru: "Лист из 6 партий с отметками победителя.",
                language: lang
            )
        case (.ticTacToe, .medium):
            return L10n.pick(
                en: "6-pack best-of-6 tournament sheet.",
                de: "6er-Turnierblatt (Best of 6).",
                ru: "Турнирный лист из 6 партий.",
                language: lang
            )
        case (.ticTacToe, .hard):
            return L10n.pick(
                en: "6-pack speed mode sheet (10s per turn).",
                de: "6er-Blitzblatt (10 Sek. pro Zug).",
                ru: "Блиц-лист из 6 партий (10 сек. на ход).",
                language: lang
            )
        case (.cryptogram, .easy):
            return L10n.pick(
                en: "Substitution cipher quote with 4 starter clues.",
                de: "Geheimzitat mit 4 Starthinweisen.",
                ru: "Зашифрованная цитата с 4 подсказками.",
                language: lang
            )
        case (.cryptogram, .medium):
            return L10n.pick(
                en: "Substitution cipher quote with 2 starter clues.",
                de: "Geheimzitat mit 2 Starthinweisen.",
                ru: "Зашифрованная цитата с 2 подсказками.",
                language: lang
            )
        case (.cryptogram, .hard):
            return L10n.pick(
                en: "Full substitution cipher with 0 starter clues.",
                de: "Geheimzitat ganz ohne Starthinweise.",
                ru: "Полный шифр без стартовых подсказок.",
                language: lang
            )
        }
    }

    private func wordCountCaption(_ count: Int) -> String {
        L10n.pick(
            en: "\(count) \(count == 1 ? "word" : "words")",
            de: "\(count) \(count == 1 ? "Wort" : "Wörter")",
            ru: "\(count) \(russianWordNoun(count))",
            language: lang
        )
    }

    private func customWordsHelperCaption(count: Int) -> String {
        if count == 0 {
            let themeName = model.theme.displayName(for: lang)
            return L10n.pick(
                en: "Comma-separated. Leave blank to use the \(themeName) word list.",
                de: "Mit Komma trennen. Leer lassen für das Thema „\(themeName)“.",
                ru: "Через запятую. Оставьте пустым для темы «\(themeName)».",
                language: lang
            )
        }
        return L10n.pick(
            en: "\(count) custom \(count == 1 ? "word" : "words") parsed. Letters are uppercased A–Z automatically.",
            de: "\(count) \(count == 1 ? "eigenes Wort" : "eigene Wörter") erkannt. Automatisch in A–Z/ÄÖÜ umgewandelt.",
            ru: "Распознано \(count) \(russianWordNoun(count)). Буквы переводятся в А–Я автоматически.",
            language: lang
        )
    }

    private func linesCountCaption(_ count: Int) -> String {
        L10n.pick(
            en: "\(count) \(count == 1 ? "line" : "lines")",
            de: "\(count) \(count == 1 ? "Zeile" : "Zeilen")",
            ru: "\(count) стр.",
            language: lang
        )
    }

    private func russianWordNoun(_ count: Int) -> String {
        let mod100 = abs(count) % 100
        let mod10 = mod100 % 10
        if mod100 >= 11 && mod100 <= 14 {
            return "слов"
        }
        switch mod10 {
        case 1: return "слово"
        case 2, 3, 4: return "слова"
        default: return "слов"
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
                && previousKey?.language == key.language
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
                seed: seedToUse,
                language: key.language
            )
        }.value

        guard !Task.isCancelled else { return }
        model.currentPuzzle = generated
    }
}
