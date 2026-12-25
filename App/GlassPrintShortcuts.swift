#if canImport(AppIntents)
import AppIntents
import Foundation

// MARK: - Shortcut Enums

@available(iOS 18.0, *)
public enum FunSlipShortcutKind: String, AppEnum, Sendable {
    case fortune
    case sudoku
    case maze
    case battleship
    case trivia
    case wouldYouRather

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Fun Slip Type")

    public static let caseDisplayRepresentations: [FunSlipShortcutKind: DisplayRepresentation] = [
        .fortune: DisplayRepresentation(title: "Fortune Slip", image: .init(systemName: "sparkles")),
        .sudoku: DisplayRepresentation(title: "Sudoku 4×4", image: .init(systemName: "square.grid.2x2")),
        .maze: DisplayRepresentation(title: "Maze", image: .init(systemName: "point.topleft.down.to.point.bottomright.curvepath")),
        .battleship: DisplayRepresentation(title: "Battleship", image: .init(systemName: "ferry")),
        .trivia: DisplayRepresentation(title: "Trivia Card", image: .init(systemName: "questionmark.circle")),
        .wouldYouRather: DisplayRepresentation(title: "Would You Rather", image: .init(systemName: "bubble.left.and.bubble.right"))
    ]
}

@available(iOS 18.0, *)
public enum ShortcutCutMode: String, AppEnum, Sendable {
    case partial
    case full

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Cut Mode")

    public static let caseDisplayRepresentations: [ShortcutCutMode: DisplayRepresentation] = [
        .partial: DisplayRepresentation(title: "Partial Cut"),
        .full: DisplayRepresentation(title: "Full Cut")
    ]

    var cutMode: CutMode {
        switch self {
        case .partial: .partial
        case .full: .full
        }
    }
}

// MARK: - Headless Print Runner

@available(iOS 18.0, *)
private enum GlassPrintShortcutRunner {
    static func resolveEndpoint(settings: PrinterSettings) async -> PrinterEndpoint? {
        let discovery = PrinterDiscoveryService(
            userDefaultsSuiteName: SharedAppGroupStore.activeUserDefaultsSuiteName
        )
        let bluetooth = await discovery.discoverBluetoothAccessories()
        if let connected = bluetooth.first {
            return connected
        }
        if let lastPrinter = SharedAppGroupStore.loadLastPrinter() {
            return lastPrinter
        }
        if settings.useSimulatorMock {
            return .simulatorMock
        }
        return nil
    }

    static func sendOrQueue(
        jobName: String,
        data: Data,
        settings: PrinterSettings,
        fallbackPayload: SharedAppGroupStore.SharedPrintPayload? = nil
    ) async -> IntentDialog {
        let lang = settings.appLanguage
        guard let endpoint = await resolveEndpoint(settings: settings) else {
            if let fallbackPayload {
                SharedAppGroupStore.savePendingPayload(fallbackPayload)
                return IntentDialog(stringLiteral: L10n.pick(
                    en: "No TM-m30 printer is ready. Saved \"\(jobName)\" for GlassPrint Studio.",
                    de: "Kein TM-m30-Drucker bereit. \"\(jobName)\" wurde für GlassPrint gespeichert.",
                    ru: "Принтер TM-m30 не готов. «\(jobName)» сохранено для GlassPrint.",
                    language: lang
                ))
            }
            return IntentDialog(stringLiteral: L10n.pick(
                en: "No TM-m30 printer is connected. Open GlassPrint to connect.",
                de: "Kein TM-m30-Drucker verbunden. Öffne GlassPrint zum Verbinden.",
                ru: "Принтер TM-m30 не подключён. Откройте GlassPrint для подключения.",
                language: lang
            ))
        }

        let manager = PrinterConnectionManager(settings: settings)
        do {
            _ = try await manager.connect(to: endpoint)
            try await manager.sendPrintJob(name: jobName, data: data, onProgress: nil)
            await manager.disconnect()
            return IntentDialog(stringLiteral: L10n.pick(
                en: "Printed \"\(jobName)\" on \(endpoint.name).",
                de: "\"\(jobName)\" auf \(endpoint.name) gedruckt.",
                ru: "Напечатано «\(jobName)» на \(endpoint.name).",
                language: lang
            ))
        } catch {
            await manager.disconnect()
            if let fallbackPayload {
                SharedAppGroupStore.savePendingPayload(fallbackPayload)
                return IntentDialog(stringLiteral: L10n.pick(
                    en: "Could not reach \(endpoint.name). Saved \"\(jobName)\" in GlassPrint.",
                    de: "\(endpoint.name) nicht erreichbar. \"\(jobName)\" in GlassPrint gespeichert.",
                    ru: "Нет связи с \(endpoint.name). «\(jobName)» сохранено в GlassPrint.",
                    language: lang
                ))
            }
            return IntentDialog(stringLiteral: L10n.pick(
                en: "Print failed on \(endpoint.name): \(error.localizedDescription)",
                de: "Druck auf \(endpoint.name) fehlgeschlagen: \(error.localizedDescription)",
                ru: "Ошибка печати на \(endpoint.name): \(error.localizedDescription)",
                language: lang
            ))
        }
    }
}

// MARK: - App Intents

@available(iOS 18.0, *)
public struct PrintQuickNoteIntent: AppIntent {
    public static let title: LocalizedStringResource = "Print Quick Note"
    public static let description = IntentDescription("Prints a formatted thermal note on your Epson TM-m30.")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "Title")
    public var noteTitle: String?

    @Parameter(title: "Text")
    public var text: String

    @Parameter(title: "Include Timestamp", default: true)
    public var includeTimestamp: Bool

    public init() {}

    public init(noteTitle: String? = nil, text: String, includeTimestamp: Bool = true) {
        self.noteTitle = noteTitle
        self.text = text
        self.includeTimestamp = includeTimestamp
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = SharedAppGroupStore.loadSettings()
        let lang = settings.appLanguage
        let resolvedTitle = noteTitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? (noteTitle ?? "")
            : L10n.pick(en: "Quick Note", de: "Kurze Notiz", ru: "Быстрая заметка", language: lang)

        let data = ReceiptTemplateEngine.buildQuickNoteESCPOS(
            title: resolvedTitle,
            body: text,
            includeTimestamp: includeTimestamp,
            settings: settings
        )
        let fallback = SharedAppGroupStore.SharedPrintPayload(
            kind: .text,
            title: resolvedTitle,
            textContent: text
        )
        let dialog = await GlassPrintShortcutRunner.sendOrQueue(
            jobName: resolvedTitle,
            data: data,
            settings: settings,
            fallbackPayload: fallback
        )
        return .result(dialog: dialog)
    }
}

@available(iOS 18.0, *)
public struct PrintQRCodeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Print QR Code"
    public static let description = IntentDescription("Prints a scannable QR label on your Epson TM-m30.")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "Headline")
    public var headline: String?

    @Parameter(title: "Content or URL")
    public var content: String

    @Parameter(title: "Footer")
    public var footer: String?

    public init() {}

    public init(headline: String? = nil, content: String, footer: String? = nil) {
        self.headline = headline
        self.content = content
        self.footer = footer
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = SharedAppGroupStore.loadSettings()
        let lang = settings.appLanguage
        let resolvedHeadline = headline?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? (headline ?? "")
            : L10n.pick(en: "QR Code", de: "QR-Code", ru: "QR-код", language: lang)

        let data = try ReceiptTemplateEngine.buildQRLabelESCPOS(
            headline: resolvedHeadline,
            subtitle: "",
            qrPayload: content,
            barcodePayload: nil,
            barcodeSymbology: .code128,
            footer: footer ?? content,
            settings: settings
        )
        let fallback = SharedAppGroupStore.SharedPrintPayload(
            kind: .url,
            title: resolvedHeadline,
            textContent: content
        )
        let dialog = await GlassPrintShortcutRunner.sendOrQueue(
            jobName: resolvedHeadline,
            data: data,
            settings: settings,
            fallbackPayload: fallback
        )
        return .result(dialog: dialog)
    }
}

@available(iOS 18.0, *)
public struct PrintFunSlipIntent: AppIntent {
    public static let title: LocalizedStringResource = "Print Fun Slip"
    public static let description = IntentDescription("Prints a fortune, puzzle, trivia card, or Would You Rather slip.")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "Slip Type", default: .fortune)
    public var slipKind: FunSlipShortcutKind

    public init() {}

    public init(slipKind: FunSlipShortcutKind = .fortune) {
        self.slipKind = slipKind
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = SharedAppGroupStore.loadSettings()
        let lang = settings.appLanguage
        let jobName: String
        let data: Data

        switch slipKind {
        case .fortune:
            let fortune = ThermalCalendarEngine.randomFortune(language: lang)
            jobName = L10n.pick(en: "Fortune Slip", de: "Glückszettel", ru: "Предсказание", language: lang)
            data = ThermalCalendarEngine.buildFortuneESCPOS(fortune: fortune, settings: settings)

        case .sudoku:
            let puzzle = ThermalPuzzleEngine.generate(
                kind: .sudoku4x4,
                difficulty: .medium,
                paperWidth: settings.paperWidth,
                language: lang
            )
            jobName = puzzle.title
            data = ThermalPuzzleEngine.buildESCPOS(puzzle: puzzle, includeSolution: true, settings: settings)

        case .maze:
            let puzzle = ThermalPuzzleEngine.generate(
                kind: .maze,
                difficulty: .medium,
                paperWidth: settings.paperWidth,
                language: lang
            )
            jobName = puzzle.title
            data = ThermalPuzzleEngine.buildESCPOS(puzzle: puzzle, includeSolution: true, settings: settings)

        case .battleship:
            let puzzle = ThermalPuzzleEngine.generate(
                kind: .battleship,
                difficulty: .medium,
                paperWidth: settings.paperWidth,
                language: lang
            )
            jobName = puzzle.title
            data = ThermalPuzzleEngine.buildESCPOS(puzzle: puzzle, includeSolution: false, settings: settings)

        case .trivia:
            let card = ThermalCalendarEngine.generateTrivia(language: lang)
            jobName = L10n.pick(en: "Trivia Card", de: "Quizkarte", ru: "Викторина", language: lang)
            data = ThermalCalendarEngine.buildTriviaESCPOS(card: card, includeAnswerFold: true, settings: settings)

        case .wouldYouRather:
            let prompt = ThermalCalendarEngine.generateWouldYouRather(language: lang)
            jobName = L10n.pick(en: "Would You Rather", de: "Entweder / Oder", ru: "Что выберешь?", language: lang)
            data = ThermalCalendarEngine.buildWouldYouRatherESCPOS(prompt: prompt, settings: settings)
        }

        let dialog = await GlassPrintShortcutRunner.sendOrQueue(
            jobName: jobName,
            data: data,
            settings: settings,
            fallbackPayload: nil
        )
        return .result(dialog: dialog)
    }
}

@available(iOS 18.0, *)
public struct FeedAndCutIntent: AppIntent {
    public static let title: LocalizedStringResource = "Feed & Cut Paper"
    public static let description = IntentDescription("Feeds and cuts paper on your Epson TM-m30.")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "Cut Mode")
    public var cutMode: ShortcutCutMode?

    public init() {}

    public init(cutMode: ShortcutCutMode? = nil) {
        self.cutMode = cutMode
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = SharedAppGroupStore.loadSettings()
        let lang = settings.appLanguage
        let resolvedCutMode = cutMode?.cutMode ?? settings.cutMode
        let data = ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            builder.initialize()
            builder.feed(lines: max(settings.extraFeedLinesBeforeCut, 3))
            builder.cut(mode: resolvedCutMode, feedMotionUnits: 0)
        }
        let dialog = await GlassPrintShortcutRunner.sendOrQueue(
            jobName: L10n.t(.feedAndCut, lang),
            data: data,
            settings: settings,
            fallbackPayload: nil
        )
        return .result(dialog: dialog)
    }
}

// MARK: - App Shortcuts Provider

@available(iOS 18.0, *)
public struct GlassPrintShortcutsProvider: AppShortcutsProvider {
    public static let shortcutTileColor: ShortcutTileColor = .blue

    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PrintQuickNoteIntent(),
            phrases: [
                "Print a note with \(.applicationName)",
                "Print quick note in \(.applicationName)"
            ],
            shortTitle: "Print Note",
            systemImageName: "note.text"
        )
        AppShortcut(
            intent: PrintQRCodeIntent(),
            phrases: [
                "Print a QR code with \(.applicationName)",
                "Print QR label in \(.applicationName)"
            ],
            shortTitle: "Print QR Code",
            systemImageName: "qrcode"
        )
        AppShortcut(
            intent: PrintFunSlipIntent(),
            phrases: [
                "Print a fun slip with \(.applicationName)",
                "Print a fortune with \(.applicationName)",
                "Print a puzzle in \(.applicationName)"
            ],
            shortTitle: "Print Fun Slip",
            systemImageName: "sparkles"
        )
        AppShortcut(
            intent: FeedAndCutIntent(),
            phrases: [
                "Feed and cut paper with \(.applicationName)",
                "Cut receipt paper in \(.applicationName)"
            ],
            shortTitle: "Feed & Cut",
            systemImageName: "scissors"
        )
    }
}
#endif
