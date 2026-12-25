import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(PDFKit)
import PDFKit
#endif

/// Unified sheet destinations coordinated by `AppState.transitionSheet(to:)`.
public enum StudioSheet: Equatable, Sendable {
    case printers
    case troubleshooter
    case settings
    case history
    case macros
    case cart
    case setup
}

/// Execution status of an individual item during batch Print Cart execution.
public enum CartItemRunStatus: String, Sendable, Equatable {
    case queued
    case printing
    case done
    case failed
}

/// Central observable application state coordinating printing, discovery, diagnostics, presets, cart, and studio modes.
@MainActor
@Observable
public final class AppState {
    // MARK: - Settings & Connection

    public var settings: PrinterSettings {
        didSet {
            SharedAppGroupStore.saveSettings(settings)
            let updatedSettings = settings
            Task { [connectionManager] in
                await connectionManager.updateSettings(updatedSettings)
            }
        }
    }

    public var connectionState: PrinterConnectionState = .disconnected
    public var activeEndpoint: PrinterEndpoint? {
        didSet {
            if let endpoint = activeEndpoint {
                SharedAppGroupStore.saveLastPrinter(endpoint)
            }
        }
    }
    public var healthStatus: PrinterHealthStatus = .disconnected
    public var simulatedBadge: PrinterHealthBadge = .online

    // MARK: - Print Job & Feedback

    public var activeJobProgress: PrintJobProgress?
    public var isPrinting: Bool = false
    public var lastErrorMessage: String?
    public var statusToastMessage: String?

    // MARK: - Studio Editor State

    public var selectedMode: StudioMode = .note
    public var quickNote: QuickNoteModel = QuickNoteModel()
    public var photoModel: PhotoPrintModel = PhotoPrintModel()
    public var qrLabelModel: QRLabelModel = QRLabelModel()
    public var templateDocument: ReceiptTemplateDocument = .preset(.dailyTodo)
    public var selectedCreativeTool: CreativeTool = .draw
    public var drawingModel: DrawingPrintModel = DrawingPrintModel()
    public var bannerDocument: BannerDocument = BannerDocument()
    #if canImport(UIKit)
    public var bannerBitmapPreview: UIImage?
    #endif
    public var puzzleModel: PuzzleEditorModel = PuzzleEditorModel()
    public var calendarFunModel: CalendarFunEditorModel = CalendarFunEditorModel()
    public var importedFileModel: ImportedFileModel = ImportedFileModel()
    public var labelDocument: ThermalLabelDocument = ThermalLabelDocument.defaultDocument(for: .english)
    public var printCopies: Int = 1
    public var printHistory: [PrintHistoryEntry] = []

    // MARK: - Presets & Print Cart

    public var savedPresets: [SavedPrintPreset] = []
    public var cartItems: [PrintCartItem] = []
    public var cartCutMode: PrintCartCutMode = .cutAfterEach
    public var isPrintingCart: Bool = false
    public var cartCurrentItemID: UUID?
    public var cartPausedItemID: UUID?
    public var cartPausedErrorMessage: String?
    public var cartItemStatuses: [UUID: CartItemRunStatus] = [:]

    // MARK: - Discovery & Diagnostics

    public var discoveredLANPrinters: [PrinterEndpoint] = []
    public var discoveredBluetoothPrinters: [PrinterEndpoint] = []
    public var savedFavorites: [PrinterEndpoint] = []
    public var isScanningSubnet: Bool = false
    public var subnetScanProgress: Double = 0.0
    public var diagnosticsResults: [DiagnosticsCheckResult] = []
    public var isRunningDiagnostics: Bool = false

    // MARK: - Presentation Flags

    public var hasCompletedSetup: Bool
    public var showSetupFlow: Bool
    public var showPrintersSheet: Bool = false
    public var showTroubleshooterSheet: Bool = false
    public var showSettingsSheet: Bool = false
    public var showQuickConnectPopover: Bool = false
    public var showHistorySheet: Bool = false
    public var showMacrosSheet: Bool = false
    public var showCartSheet: Bool = false

    // MARK: - Core Services

    private let connectionManager: PrinterConnectionManager
    private let discoveryService: PrinterDiscoveryService
    private let diagnosticsService: PrinterDiagnosticsService
    private var toastClearTask: Task<Void, Never>?
    private var sheetTransitionTask: Task<Void, Never>?
    private var cartCancelRequested: Bool = false
    private static var mediumDateFormatters: [AppLanguage: DateFormatter] = [:]

    public init() {
        let loadedSettings = SharedAppGroupStore.loadSettings()
        let setupCompleted = SharedAppGroupStore.hasCompletedSetup()
        let initialLanguage = loadedSettings.appLanguage
        self.settings = loadedSettings
        self.hasCompletedSetup = setupCompleted
        self.showSetupFlow = !setupCompleted
        self.printHistory = PrintHistoryStore.loadEntries()
        self.savedPresets = CustomPresetStore.load()
        let loadedCart = PrintCartStore.load()
        self.cartItems = loadedCart
        self.cartItemStatuses = Dictionary(uniqueKeysWithValues: loadedCart.map { ($0.id, .queued) })
        self.labelDocument = ThermalLabelDocument.defaultDocument(for: initialLanguage)
        self.connectionManager = PrinterConnectionManager(settings: loadedSettings)
        self.discoveryService = PrinterDiscoveryService(userDefaultsSuiteName: SharedAppGroupStore.activeUserDefaultsSuiteName)
        self.diagnosticsService = PrinterDiagnosticsService()

        if initialLanguage != .english {
            self.quickNote = QuickNoteModel.defaultNote(for: initialLanguage)
            self.bannerDocument = BannerDocument.defaultDocument(for: initialLanguage)
            self.templateDocument = ReceiptTemplateDocument.preset(self.templateDocument.kind, language: initialLanguage)
            self.qrLabelModel = QRLabelModel.defaultModel(for: initialLanguage)
            self.puzzleModel.currentPuzzle = ThermalPuzzleEngine.generate(
                kind: self.puzzleModel.kind,
                difficulty: self.puzzleModel.difficulty,
                theme: self.puzzleModel.theme,
                paperWidth: loadedSettings.paperWidth,
                seed: self.puzzleModel.currentPuzzle.seed,
                language: initialLanguage
            )
            self.calendarFunModel.calendarTitle = Self.defaultCalendarTitle(for: initialLanguage)
            self.calendarFunModel.weekTitle = Self.defaultWeekTitle(for: initialLanguage)
            self.calendarFunModel.billSplit = BillSplitInput.defaultInput(for: initialLanguage)
            self.calendarFunModel.currentFortune = ThermalCalendarEngine.randomFortune(language: initialLanguage)
            self.calendarFunModel.triviaCard = ThermalCalendarEngine.generateTrivia(seed: 2026, language: initialLanguage)
            self.calendarFunModel.wouldYouRather = ThermalCalendarEngine.generateWouldYouRather(seed: 2026, language: initialLanguage)
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.autoDetectAndConnectIfAvailable()
        }
    }

    // MARK: - Sheet Transitions

    public func transitionSheet(to target: StudioSheet) {
        sheetTransitionTask?.cancel()

        let hadOpenSheet = showPrintersSheet
            || showTroubleshooterSheet
            || showSettingsSheet
            || showHistorySheet
            || showMacrosSheet
            || showCartSheet
            || showSetupFlow

        showPrintersSheet = false
        showTroubleshooterSheet = false
        showSettingsSheet = false
        showHistorySheet = false
        showMacrosSheet = false
        showCartSheet = false
        showSetupFlow = false

        let openTarget: @MainActor (AppState) -> Void = { state in
            switch target {
            case .printers: state.showPrintersSheet = true
            case .troubleshooter: state.showTroubleshooterSheet = true
            case .settings: state.showSettingsSheet = true
            case .history: state.showHistorySheet = true
            case .macros: state.showMacrosSheet = true
            case .cart: state.showCartSheet = true
            case .setup: state.showSetupFlow = true
            }
        }

        if hadOpenSheet {
            sheetTransitionTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, let self else { return }
                openTarget(self)
            }
        } else {
            openTarget(self)
        }
    }

    // MARK: - Localization

    public func setLanguage(_ language: AppLanguage) {
        let previousLanguage = settings.appLanguage
        let previousNoteDefault = QuickNoteModel.defaultNote(for: previousLanguage)
        let previousBannerDefault = BannerDocument.defaultDocument(for: previousLanguage)

        settings.appLanguage = language

        // Smart thermal code-page update: Cyrillic PC866 for Russian (preserving UTF-8),
        // and WPC1252 when moving off PC866 to English or German.
        if language == .russian {
            if settings.codePage != .utf8 {
                settings.codePage = .cp866
            }
        } else if settings.codePage == .cp866 {
            settings.codePage = .wpc1252
        }

        puzzleModel.currentPuzzle = ThermalPuzzleEngine.generate(
            kind: puzzleModel.kind,
            difficulty: puzzleModel.difficulty,
            theme: puzzleModel.theme,
            customWords: parseCustomWords(puzzleModel.customWordsText),
            paperWidth: settings.paperWidth,
            seed: puzzleModel.currentPuzzle.seed,
            language: language
        )
        calendarFunModel.currentFortune = ThermalCalendarEngine.randomFortune(language: language)
        calendarFunModel.triviaCard = ThermalCalendarEngine.generateTrivia(seed: 2026, language: language)
        calendarFunModel.wouldYouRather = ThermalCalendarEngine.generateWouldYouRather(seed: 2026, language: language)

        let stockNotes = [
            previousNoteDefault,
            QuickNoteModel.defaultNote(for: .english),
            QuickNoteModel.defaultNote(for: .german),
            QuickNoteModel.defaultNote(for: .russian)
        ]
        if stockNotes.contains(where: { $0.title == quickNote.title && $0.body == quickNote.body }) {
            let keepTimestamp = quickNote.includeTimestamp
            var updatedNote = QuickNoteModel.defaultNote(for: language)
            updatedNote.includeTimestamp = keepTimestamp
            quickNote = updatedNote
        }

        let stockBanners = [
            previousBannerDefault,
            BannerDocument.defaultDocument(for: .english),
            BannerDocument.defaultDocument(for: .german),
            BannerDocument.defaultDocument(for: .russian)
        ]
        if stockBanners.contains(where: { $0.text == bannerDocument.text && $0.subtitle == bannerDocument.subtitle }) {
            let newBanner = BannerDocument.defaultDocument(for: language)
            bannerDocument.text = newBanner.text
            bannerDocument.subtitle = newBanner.subtitle
        }

        let stockTemplates = AppLanguage.allCases.map {
            ReceiptTemplateDocument.preset(templateDocument.kind, language: $0)
        }
        if stockTemplates.contains(where: {
            $0.title == templateDocument.title
                && $0.subtitle == templateDocument.subtitle
                && $0.footerNote == templateDocument.footerNote
        }) {
            templateDocument = ReceiptTemplateDocument.preset(templateDocument.kind, language: language)
        }

        let stockQRModels = AppLanguage.allCases.map { QRLabelModel.defaultModel(for: $0) }
        if stockQRModels.contains(where: {
            $0.headline == qrLabelModel.headline
                && $0.subtitle == qrLabelModel.subtitle
                && $0.footer == qrLabelModel.footer
        }) {
            qrLabelModel = QRLabelModel.defaultModel(for: language)
        }

        let stockCalTitles = AppLanguage.allCases.map { Self.defaultCalendarTitle(for: $0) }
        if stockCalTitles.contains(calendarFunModel.calendarTitle) {
            calendarFunModel.calendarTitle = Self.defaultCalendarTitle(for: language)
        }

        let stockWeekTitles = AppLanguage.allCases.map { Self.defaultWeekTitle(for: $0) }
        if stockWeekTitles.contains(calendarFunModel.weekTitle) {
            calendarFunModel.weekTitle = Self.defaultWeekTitle(for: language)
        }

        let stockBills = AppLanguage.allCases.map { BillSplitInput.defaultInput(for: $0) }
        if stockBills.contains(where: { $0.title == calendarFunModel.billSplit.title && $0.participantNames == calendarFunModel.billSplit.participantNames }) {
            var updatedBill = BillSplitInput.defaultInput(for: language)
            updatedBill.subtotal = calendarFunModel.billSplit.subtotal
            updatedBill.tipPercent = calendarFunModel.billSplit.tipPercent
            updatedBill.peopleCount = calendarFunModel.billSplit.peopleCount
            calendarFunModel.billSplit = updatedBill
        }

        let stockLabels = AppLanguage.allCases.map { ThermalLabelDocument.defaultDocument(for: $0) }
        if stockLabels.contains(where: {
            $0.boxCode == labelDocument.boxCode
                && $0.boxCategory == labelDocument.boxCategory
                && $0.boxItems == labelDocument.boxItems
                && $0.itemName == labelDocument.itemName
                && $0.badgeFullName == labelDocument.badgeFullName
                && $0.ticketEventTitle == labelDocument.ticketEventTitle
        }) {
            var updatedLabel = ThermalLabelDocument.defaultDocument(for: language)
            updatedLabel.kind = labelDocument.kind
            labelDocument = updatedLabel
        }

        HapticEngine.impactLight()
    }

    // MARK: - Guided Setup & Auto-Detection

    public func completeSetup() {
        hasCompletedSetup = true
        SharedAppGroupStore.setHasCompletedSetup(true)
        showSetupFlow = false
        HapticEngine.success()
    }

    public func openSetupFlow() {
        showSetupFlow = true
        HapticEngine.impactLight()
    }

    public func autoDetectAndConnectIfAvailable() async {
        savedFavorites = await discoveryService.loadFavorites()
        discoveredBluetoothPrinters = await discoveryService.discoverBluetoothAccessories()

        if case .connected = connectionState {
            healthStatus = await connectionManager.pollHealthOnce()
            return
        }
        if case .connecting = connectionState {
            return
        }

        if let bluetoothPrinter = discoveredBluetoothPrinters.first {
            await connect(to: bluetoothPrinter)
            return
        }

        if let lastPrinter = SharedAppGroupStore.loadLastPrinter() {
            await connect(to: lastPrinter)
            return
        }

        if settings.useSimulatorMock {
            await connect(to: .simulatorMock)
        }
    }

    // MARK: - Connection Lifecycle

    public func connect(to endpoint: PrinterEndpoint) async {
        lastErrorMessage = nil
        connectionState = .connecting(endpoint)
        activeEndpoint = endpoint
        HapticEngine.impactLight()

        do {
            let status = try await connectionManager.connect(to: endpoint)
            connectionState = .connected(endpoint)
            activeEndpoint = endpoint
            healthStatus = status
            if endpoint.transportType == .simulatorMock {
                simulatedBadge = status.badge
            }

            await connectionManager.startHealthPolling(intervalSeconds: 4.0) { [weak self] updatedStatus in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.healthStatus = updatedStatus
                }
            }

            showToast(L10n.pick(
                en: "Connected to \(endpoint.name)",
                de: "Verbunden mit \(endpoint.name)",
                ru: "Подключено к \(endpoint.name)",
                language: settings.appLanguage
            ))
            HapticEngine.success()
        } catch {
            let message = error.localizedDescription
            connectionState = .failed(message)
            healthStatus = .disconnected
            lastErrorMessage = message
            HapticEngine.error()
        }
    }

    public func disconnect() async {
        await connectionManager.stopHealthPolling()
        await connectionManager.disconnect()
        connectionState = .disconnected
        activeEndpoint = nil
        healthStatus = .disconnected
        showToast(L10n.pick(
            en: "Printer disconnected",
            de: "Drucker getrennt",
            ru: "Принтер отключён",
            language: settings.appLanguage
        ))
        HapticEngine.impactLight()
    }

    public func toggleSimulatorMock(_ enabled: Bool) async {
        settings.useSimulatorMock = enabled
        if enabled {
            await connect(to: .simulatorMock)
        } else if activeEndpoint?.transportType == .simulatorMock {
            await disconnect()
        }
    }

    public func updateSimulatedBadge(_ badge: PrinterHealthBadge) async {
        simulatedBadge = badge
        await connectionManager.setMockSimulatedBadge(badge)
        if activeEndpoint?.transportType == .simulatorMock {
            healthStatus = .simulated(badge)
        }
        HapticEngine.impactLight()
    }

    // MARK: - Printing Actions

    private struct BuiltStudioJob {
        let name: String
        let modeLabel: String
        let iconName: String
        let previewSnippet: String
        let paperWidth: PaperWidth
        let data: Data
    }

    private func buildCurrentStudioJob(includeTrailingCut: Bool) async throws -> BuiltStudioJob? {
        var effectiveSettings = settings
        if !includeTrailingCut {
            effectiveSettings.autoCut = false
        }
        let lang = effectiveSettings.appLanguage

        switch selectedMode {
        case .note:
            let fallbackTitle = L10n.pick(en: "Quick Note", de: "Kurze Notiz", ru: "Быстрая заметка", language: lang)
            let jobName = quickNote.title.isEmpty ? fallbackTitle : quickNote.title
            let data = ReceiptTemplateEngine.buildQuickNoteESCPOS(
                title: quickNote.title,
                body: quickNote.body,
                includeTimestamp: quickNote.includeTimestamp,
                settings: effectiveSettings
            )
            return BuiltStudioJob(
                name: jobName,
                modeLabel: L10n.t(.modeNote, lang),
                iconName: "note.text",
                previewSnippet: String(quickNote.body.prefix(80)),
                paperWidth: effectiveSettings.paperWidth,
                data: data
            )

        case .photo:
            #if canImport(UIKit)
            let paperWidth = effectiveSettings.paperWidth
            let algorithm = photoModel.ditheringAlgorithm
            let adjustments = effectiveImageAdjustments(photoModel.adjustments)

            switch photoModel.captureMode {
            case .photobooth:
                guard !photoModel.photoboothImages.isEmpty else {
                    lastErrorMessage = L10n.pick(
                        en: "Add 1 to 4 photos to build a photobooth strip before printing.",
                        de: "Füge vor dem Drucken 1 bis 4 Fotos für den Fotostreifen hinzu.",
                        ru: "Добавьте от 1 до 4 фото для фотоленты перед печатью.",
                        language: lang
                    )
                    HapticEngine.warning()
                    return nil
                }
                let stripImages = Array(photoModel.photoboothImages.prefix(4))
                let stripTitle = photoModel.caption
                let showSprockets = photoModel.showSprockets
                let dateText = Self.cachedMediumDateFormatter(for: lang).string(from: Date())
                let jobName = stripTitle.isEmpty
                    ? L10n.pick(en: "Photobooth Strip", de: "Fotostreifen", ru: "Фотолента", language: lang)
                    : stripTitle
                let modeLabel = L10n.pick(en: "Photobooth", de: "Fotokabine", ru: "Фотобудка", language: lang)
                let stripBitmap = await Task.detached(priority: .userInitiated) {
                    UIImageRasterBridge.renderPhotoboothStrip(
                        images: stripImages,
                        title: stripTitle,
                        dateText: dateText,
                        showSprockets: showSprockets,
                        paperWidth: paperWidth,
                        algorithm: algorithm,
                        options: adjustments
                    )
                }.value
                guard let stripBitmap else {
                    lastErrorMessage = L10n.pick(
                        en: "Unable to render the photobooth strip.",
                        de: "Fotostreifen konnte nicht gerendert werden.",
                        ru: "Не удалось сформировать фотоленту.",
                        language: lang
                    )
                    HapticEngine.error()
                    return nil
                }
                let data = ReceiptTemplateEngine.buildPhotoboothESCPOS(
                    bitmap: stripBitmap,
                    settings: effectiveSettings
                )
                return BuiltStudioJob(
                    name: jobName,
                    modeLabel: modeLabel,
                    iconName: "film",
                    previewSnippet: "\(stripImages.count) • \(algorithm.displayName(for: lang))",
                    paperWidth: paperWidth,
                    data: data
                )

            case .docScan:
                let scanSource = photoModel.docScanSourceImage
                let scanPreviewFallback = photoModel.docScanPreviewImage
                guard scanSource != nil || scanPreviewFallback != nil else {
                    lastErrorMessage = L10n.pick(
                        en: "Scan a document before printing.",
                        de: "Scanne vor dem Drucken ein Dokument.",
                        ru: "Отсканируйте документ перед печатью.",
                        language: lang
                    )
                    HapticEngine.warning()
                    return nil
                }
                let scanOptions = photoModel.docScanOptions
                let bitmap: MonochromeBitmap?
                if let scanSource {
                    bitmap = await Task.detached(priority: .userInitiated) {
                        guard let grayscale = UIImageRasterBridge.makeGrayscaleImage(
                            from: scanSource,
                            targetWidth: paperWidth.dotWidth
                        ) else {
                            return nil
                        }
                        let enhanced = DocumentScanFilter.enhance(grayscale, options: scanOptions)
                        return DitheringEngine.dither(enhanced, algorithm: .threshold, options: adjustments)
                    }.value
                } else if let scanPreviewFallback {
                    bitmap = await Task.detached(priority: .userInitiated) {
                        UIImageRasterBridge.makeDitheredBitmap(
                            from: scanPreviewFallback,
                            paperWidth: paperWidth,
                            algorithm: .threshold,
                            options: adjustments
                        )
                    }.value
                } else {
                    bitmap = nil
                }
                guard let bitmap else {
                    lastErrorMessage = L10n.pick(
                        en: "Unable to process the scanned document.",
                        de: "Das gescannte Dokument konnte nicht verarbeitet werden.",
                        ru: "Не удалось обработать скан документа.",
                        language: lang
                    )
                    HapticEngine.error()
                    return nil
                }
                let jobName = photoModel.caption.isEmpty ? L10n.t(.docScan, lang) : photoModel.caption
                let data = ReceiptTemplateEngine.buildPhotoESCPOS(
                    bitmap: bitmap,
                    caption: photoModel.caption,
                    showBorderFrame: false,
                    settings: effectiveSettings
                )
                return BuiltStudioJob(
                    name: jobName,
                    modeLabel: L10n.t(.docScan, lang),
                    iconName: "doc.viewfinder",
                    previewSnippet: "\(bitmap.width)×\(bitmap.height) px",
                    paperWidth: paperWidth,
                    data: data
                )

            case .single:
                guard let sourceImage = photoModel.sourceImage else {
                    lastErrorMessage = L10n.pick(
                        en: "Choose a photo or load the sample graphic before printing.",
                        de: "Wähle vor dem Drucken ein Foto oder die Beispielgrafik aus.",
                        ru: "Выберите фото или загрузите образец перед печатью.",
                        language: lang
                    )
                    HapticEngine.warning()
                    return nil
                }
                let jobName = photoModel.caption.isEmpty
                    ? L10n.pick(en: "Photo Print", de: "Fotodruck", ru: "Печать фото", language: lang)
                    : photoModel.caption
                let bitmap = await Task.detached(priority: .userInitiated) {
                    UIImageRasterBridge.makeDitheredBitmap(
                        from: sourceImage,
                        paperWidth: paperWidth,
                        algorithm: algorithm,
                        options: adjustments
                    )
                }.value
                guard let bitmap else {
                    lastErrorMessage = L10n.pick(
                        en: "Unable to rasterize the selected image.",
                        de: "Das ausgewählte Bild konnte nicht gerastert werden.",
                        ru: "Не удалось растеризовать выбранное изображение.",
                        language: lang
                    )
                    HapticEngine.error()
                    return nil
                }
                let data = ReceiptTemplateEngine.buildPhotoESCPOS(
                    bitmap: bitmap,
                    caption: photoModel.caption,
                    showBorderFrame: photoModel.showBorderFrame,
                    settings: effectiveSettings
                )
                return BuiltStudioJob(
                    name: jobName,
                    modeLabel: L10n.t(.modePhoto, lang),
                    iconName: "photo",
                    previewSnippet: photoModel.caption.isEmpty ? algorithm.displayName(for: lang) : photoModel.caption,
                    paperWidth: paperWidth,
                    data: data
                )
            }
            #else
            lastErrorMessage = "Photo rasterization requires UIKit."
            return nil
            #endif

        case .qrLabel:
            let jobName = qrLabelModel.headline.isEmpty ? L10n.t(.modeQRLabel, lang) : qrLabelModel.headline
            let data = try ReceiptTemplateEngine.buildQRLabelESCPOS(
                headline: qrLabelModel.headline,
                subtitle: qrLabelModel.subtitle,
                qrPayload: qrLabelModel.resolvedQRPayload,
                barcodePayload: qrLabelModel.resolvedBarcodePayload,
                barcodeSymbology: qrLabelModel.barcodeSymbology,
                footer: qrLabelModel.footer,
                settings: effectiveSettings
            )
            return BuiltStudioJob(
                name: jobName,
                modeLabel: L10n.t(.modeQRLabel, lang),
                iconName: "qrcode",
                previewSnippet: qrLabelModel.resolvedQRPayload ?? qrLabelModel.resolvedBarcodePayload ?? qrLabelModel.subtitle,
                paperWidth: effectiveSettings.paperWidth,
                data: data
            )

        case .templates:
            let kindTitle = templateDocument.kind.title(for: lang)
            let jobName = templateDocument.title.isEmpty ? kindTitle : templateDocument.title
            let data = ReceiptTemplateEngine.buildESCPOS(
                document: templateDocument,
                settings: effectiveSettings
            )
            return BuiltStudioJob(
                name: jobName,
                modeLabel: kindTitle,
                iconName: templateDocument.kind.icon,
                previewSnippet: templateDocument.subtitle.isEmpty ? templateDocument.kind.subtitle(for: lang) : templateDocument.subtitle,
                paperWidth: effectiveSettings.paperWidth,
                data: data
            )

        case .creative:
            switch selectedCreativeTool {
            case .draw:
                guard let bitmap = drawingModel.renderedBitmap else {
                    lastErrorMessage = L10n.pick(
                        en: "Draw a doodle or add a stamp before printing.",
                        de: "Zeichne eine Skizze oder füge vor dem Drucken einen Stempel hinzu.",
                        ru: "Нарисуйте эскиз или добавьте штамп перед печатью.",
                        language: lang
                    )
                    HapticEngine.warning()
                    return nil
                }
                let jobName = drawingModel.title.isEmpty
                    ? L10n.pick(en: "Quick Doodle", de: "Kurze Skizze", ru: "Быстрый рисунок", language: lang)
                    : drawingModel.title
                let data = ReceiptTemplateEngine.buildDrawingESCPOS(
                    bitmap: bitmap,
                    title: drawingModel.title,
                    settings: effectiveSettings
                )
                return BuiltStudioJob(
                    name: jobName,
                    modeLabel: L10n.t(.toolDraw, lang),
                    iconName: "scribble.variable",
                    previewSnippet: "\(bitmap.width)×\(bitmap.height) px",
                    paperWidth: effectiveSettings.paperWidth,
                    data: data
                )

            case .banner:
                let jobName = bannerDocument.text.isEmpty
                    ? L10n.pick(en: "Thermal Banner", de: "Thermo-Banner", ru: "Термобаннер", language: lang)
                    : bannerDocument.text
                let doc = bannerDocument
                let snapshotSettings = effectiveSettings
                let data = await Task.detached(priority: .userInitiated) {
                    ThermalBannerEngine.buildESCPOS(document: doc, settings: snapshotSettings)
                }.value
                return BuiltStudioJob(
                    name: jobName,
                    modeLabel: L10n.t(.toolBanner, lang),
                    iconName: "textformat.size",
                    previewSnippet: "\(bannerDocument.orientation.displayName(for: lang)) • \(bannerDocument.decoration.displayName(for: lang))",
                    paperWidth: effectiveSettings.paperWidth,
                    data: data
                )

            case .puzzle:
                let puzzle = puzzleModel.currentPuzzle
                let data = ThermalPuzzleEngine.buildESCPOS(
                    puzzle: puzzle,
                    includeSolution: puzzleModel.includeSolution,
                    settings: effectiveSettings
                )
                return BuiltStudioJob(
                    name: puzzle.title,
                    modeLabel: puzzle.kind.displayName(for: lang),
                    iconName: puzzle.kind.systemImage,
                    previewSnippet: "\(puzzle.subtitle) • #\(puzzle.seed)",
                    paperWidth: effectiveSettings.paperWidth,
                    data: data
                )

            case .calendarFun:
                switch calendarFunModel.kind {
                case .monthCalendar:
                    let fallback = L10n.pick(en: "Month Calendar", de: "Monatskalender", ru: "Календарь на месяц", language: lang)
                    let data = ThermalCalendarEngine.buildMonthCalendarESCPOS(
                        year: calendarFunModel.year,
                        month: calendarFunModel.month,
                        highlightDay: nil,
                        title: calendarFunModel.calendarTitle,
                        notesPrompt: calendarFunModel.includeNotesLines,
                        settings: effectiveSettings
                    )
                    return BuiltStudioJob(
                        name: calendarFunModel.calendarTitle.isEmpty ? fallback : calendarFunModel.calendarTitle,
                        modeLabel: CalendarFunKind.monthCalendar.displayName(for: lang),
                        iconName: "calendar",
                        previewSnippet: "\(calendarFunModel.year)-\(String(format: "%02d", calendarFunModel.month))",
                        paperWidth: effectiveSettings.paperWidth,
                        data: data
                    )

                case .weeklyPlanner:
                    let fallback = L10n.pick(en: "Weekly Planner", de: "Wochenplaner", ru: "План недели", language: lang)
                    let data = ThermalCalendarEngine.buildWeeklyPlannerESCPOS(
                        weekTitle: calendarFunModel.weekTitle,
                        settings: effectiveSettings
                    )
                    return BuiltStudioJob(
                        name: calendarFunModel.weekTitle.isEmpty ? fallback : calendarFunModel.weekTitle,
                        modeLabel: CalendarFunKind.weeklyPlanner.displayName(for: lang),
                        iconName: "checklist",
                        previewSnippet: L10n.pick(en: "Mon–Sun checklist", de: "Mo–So Checkliste", ru: "Пн–Вс чек-лист", language: lang),
                        paperWidth: effectiveSettings.paperWidth,
                        data: data
                    )

                case .billSplitter:
                    let input = calendarFunModel.billSplit
                    let breakdown = ThermalCalendarEngine.computeBillSplit(input)
                    let currency = ThermalCalendarEngine.currencySymbol(for: lang)
                    let fallback = L10n.pick(en: "Bill Split", de: "Rechnung teilen", ru: "Разделить счёт", language: lang)
                    let count = max(1, input.peopleCount)
                    let snippet = L10n.pick(
                        en: String(format: "%@%.2f each (%d people)", currency, breakdown.perPerson, count),
                        de: String(format: "%.2f %@ pro Person (%d Pers.)", breakdown.perPerson, currency, count),
                        ru: String(format: "%.2f %@ с чел. (%d чел.)", breakdown.perPerson, currency, count),
                        language: lang
                    )
                    let data = ThermalCalendarEngine.buildBillSplitESCPOS(
                        input: input,
                        settings: effectiveSettings
                    )
                    return BuiltStudioJob(
                        name: input.title.isEmpty ? fallback : input.title,
                        modeLabel: CalendarFunKind.billSplitter.displayName(for: lang),
                        iconName: "divide.circle",
                        previewSnippet: snippet,
                        paperWidth: effectiveSettings.paperWidth,
                        data: data
                    )

                case .fortuneSlip:
                    let fortune = calendarFunModel.currentFortune
                    let data = ThermalCalendarEngine.buildFortuneESCPOS(
                        fortune: fortune,
                        settings: effectiveSettings
                    )
                    return BuiltStudioJob(
                        name: L10n.pick(en: "Fortune Slip", de: "Glückszettel", ru: "Предсказание", language: lang),
                        modeLabel: CalendarFunKind.fortuneSlip.displayName(for: lang),
                        iconName: "sparkles",
                        previewSnippet: String(fortune.quote.prefix(80)),
                        paperWidth: effectiveSettings.paperWidth,
                        data: data
                    )

                case .triviaCard:
                    let card = calendarFunModel.triviaCard
                    let data = ThermalCalendarEngine.buildTriviaESCPOS(
                        card: card,
                        includeAnswerFold: calendarFunModel.includeAnswerFold,
                        settings: effectiveSettings
                    )
                    return BuiltStudioJob(
                        name: L10n.pick(en: "Trivia Card", de: "Quizkarte", ru: "Викторина", language: lang),
                        modeLabel: CalendarFunKind.triviaCard.displayName(for: lang),
                        iconName: "questionmark.circle",
                        previewSnippet: String(card.question.prefix(80)),
                        paperWidth: effectiveSettings.paperWidth,
                        data: data
                    )

                case .wouldYouRather:
                    let prompt = calendarFunModel.wouldYouRather
                    let data = ThermalCalendarEngine.buildWouldYouRatherESCPOS(
                        prompt: prompt,
                        settings: effectiveSettings
                    )
                    return BuiltStudioJob(
                        name: L10n.pick(en: "Would You Rather", de: "Entweder / Oder", ru: "Что выберешь?", language: lang),
                        modeLabel: CalendarFunKind.wouldYouRather.displayName(for: lang),
                        iconName: "bubble.left.and.bubble.right",
                        previewSnippet: "\(prompt.optionA) / \(prompt.optionB)",
                        paperWidth: effectiveSettings.paperWidth,
                        data: data
                    )
                }

            case .fileImport:
                switch importedFileModel.kind {
                case .pdf:
                    #if canImport(UIKit)
                    guard let pdfData = importedFileModel.pdfData else {
                        lastErrorMessage = L10n.pick(
                            en: "Choose a PDF file before printing.",
                            de: "Wähle vor dem Drucken eine PDF-Datei aus.",
                            ru: "Выберите PDF-файл перед печатью.",
                            language: lang
                        )
                        HapticEngine.warning()
                        return nil
                    }
                    let cap = max(1, min(importedFileModel.pdfPageCount, 20))
                    let lower = max(1, min(importedFileModel.startPage, cap))
                    let upper = max(lower, min(importedFileModel.endPage, cap))
                    let paperWidth = effectiveSettings.paperWidth
                    let dithering = importedFileModel.dithering
                    let pdfAdjustments = effectiveImageAdjustments(.init())
                    let jobName = importedFileModel.fileName.isEmpty
                        ? L10n.pick(en: "Imported PDF", de: "Importiertes PDF", ru: "Импортированный PDF", language: lang)
                        : importedFileModel.fileName
                    let previewSnippet = lower == upper
                        ? L10n.pick(en: "Page \(lower)", de: "Seite \(lower)", ru: "Стр. \(lower)", language: lang)
                        : L10n.pick(en: "Pages \(lower)–\(upper)", de: "Seiten \(lower)–\(upper)", ru: "Стр. \(lower)–\(upper)", language: lang)

                    let bitmaps = await Task.detached(priority: .userInitiated) { () -> [MonochromeBitmap] in
                        let renderedPages = UIImageRasterBridge.renderPDFPages(
                            from: pdfData,
                            paperWidth: paperWidth,
                            maxPages: upper
                        )
                        guard renderedPages.count >= lower else { return [] }
                        return renderedPages[(lower - 1)...].map { page in
                            DitheringEngine.dither(page, algorithm: dithering, options: pdfAdjustments)
                        }
                    }.value
                    guard !bitmaps.isEmpty else {
                        lastErrorMessage = L10n.pick(
                            en: "Unable to rasterize the selected PDF pages.",
                            de: "Die ausgewählten PDF-Seiten konnten nicht gerastert werden.",
                            ru: "Не удалось растеризовать выбранные страницы PDF.",
                            language: lang
                        )
                        HapticEngine.error()
                        return nil
                    }
                    let snapshotSettings = effectiveSettings
                    let data = ESCPOSBuilder.build(paperWidth: snapshotSettings.paperWidth) { builder in
                        builder.initialize()
                        builder.codePage(snapshotSettings.codePage)
                        for (index, bitmap) in bitmaps.enumerated() {
                            builder.rasterImage(bitmap, mode: .normal, maxBandHeight: 256)
                            if index < bitmaps.count - 1 {
                                builder.feed(lines: 2)
                            }
                        }
                        builder.feed(lines: snapshotSettings.extraFeedLinesBeforeCut)
                        if includeTrailingCut && snapshotSettings.autoCut {
                            builder.cut(mode: snapshotSettings.cutMode, feedMotionUnits: 0)
                        }
                    }
                    return BuiltStudioJob(
                        name: jobName,
                        modeLabel: "PDF",
                        iconName: "doc.richtext",
                        previewSnippet: previewSnippet,
                        paperWidth: paperWidth,
                        data: data
                    )
                    #else
                    lastErrorMessage = "PDF rasterization requires UIKit."
                    return nil
                    #endif

                case .text:
                    let jobName = importedFileModel.fileName.isEmpty
                        ? L10n.pick(en: "Imported Text", de: "Importierter Text", ru: "Импортированный текст", language: lang)
                        : importedFileModel.fileName
                    let data = ReceiptTemplateEngine.buildQuickNoteESCPOS(
                        title: importedFileModel.includeHeader ? importedFileModel.fileName : "",
                        body: importedFileModel.textContent,
                        includeTimestamp: importedFileModel.includeTimestamp,
                        settings: effectiveSettings
                    )
                    return BuiltStudioJob(
                        name: jobName,
                        modeLabel: L10n.pick(en: "Text File", de: "Textdatei", ru: "Текстовый файл", language: lang),
                        iconName: "doc.text",
                        previewSnippet: String(importedFileModel.textContent.prefix(80)),
                        paperWidth: effectiveSettings.paperWidth,
                        data: data
                    )

                case nil:
                    lastErrorMessage = L10n.pick(
                        en: "Choose a PDF or text file before printing.",
                        de: "Wähle vor dem Drucken eine PDF- oder Textdatei aus.",
                        ru: "Выберите PDF или текстовый файл перед печатью.",
                        language: lang
                    )
                    HapticEngine.warning()
                    return nil
                }

            case .labels:
                let kindName = labelDocument.kind.displayName(for: lang)
                let jobName: String
                switch labelDocument.kind {
                case .storageBox:
                    jobName = labelDocument.boxCode.isEmpty ? kindName : labelDocument.boxCode
                case .fridgeExpiry:
                    jobName = labelDocument.itemName.isEmpty ? kindName : labelDocument.itemName
                case .nameBadge:
                    jobName = labelDocument.badgeFullName.isEmpty ? kindName : labelDocument.badgeFullName
                case .tearOffTicket:
                    jobName = labelDocument.ticketEventTitle.isEmpty ? kindName : labelDocument.ticketEventTitle
                }
                let data = ThermalLabelEngine.buildESCPOS(
                    document: labelDocument,
                    settings: effectiveSettings,
                    includeTrailingCut: includeTrailingCut
                )
                return BuiltStudioJob(
                    name: jobName,
                    modeLabel: L10n.t(.toolLabels, lang),
                    iconName: "tag.fill",
                    previewSnippet: kindName,
                    paperWidth: effectiveSettings.paperWidth,
                    data: data
                )
            }
        }
    }

    public func printCurrentStudioDocument() async {
        guard !isPrinting else { return }
        lastErrorMessage = nil

        if !(await ensureConnectedForPrinting()) {
            return
        }

        do {
            guard let built = try await buildCurrentStudioJob(includeTrailingCut: true) else {
                return
            }
            let copies = min(max(printCopies, 1), 10)
            let finalPayload: Data
            if copies > 1 {
                finalPayload = ESCPOSBuilder.buildCopies(copies: copies, paperWidth: built.paperWidth) { builder in
                    builder.raw(built.data)
                }
            } else {
                finalPayload = built.data
            }
            let displayName = copies > 1 ? "\(built.name) (\(copies)×)" : built.name

            await executePrintJob(
                name: displayName,
                data: finalPayload,
                modeLabel: built.modeLabel,
                iconName: built.iconName,
                previewSnippet: built.previewSnippet,
                recordInHistory: true
            )
        } catch {
            lastErrorMessage = error.localizedDescription
            HapticEngine.error()
        }
    }

    public func feedAndCut(mode overrideCutMode: CutMode? = nil) async {
        guard !isPrinting else { return }
        lastErrorMessage = nil
        if !(await ensureConnectedForPrinting()) {
            return
        }

        let currentSettings = settings
        let resolvedCutMode = overrideCutMode ?? currentSettings.cutMode
        let data = ESCPOSBuilder.build(paperWidth: currentSettings.paperWidth) { builder in
            builder.initialize()
            builder.feed(lines: max(currentSettings.extraFeedLinesBeforeCut, 3))
            builder.cut(mode: resolvedCutMode, feedMotionUnits: 0)
        }
        await executePrintJob(name: L10n.t(.feedAndCut, currentSettings.appLanguage), data: data)
    }

    public func printTestPage() async {
        guard !isPrinting else { return }
        lastErrorMessage = nil
        if !(await ensureConnectedForPrinting()) {
            return
        }

        let lang = settings.appLanguage
        let endpoint = activeEndpoint ?? .simulatorMock
        let summary: String
        switch endpoint.transportType {
        case .lanTCP:
            summary = "LAN \(endpoint.host ?? "Unknown"):\(endpoint.port ?? 9100)"
        case .bluetoothMFi:
            summary = "Bluetooth MFi (com.epson.escpos)"
        case .simulatorMock:
            summary = PrinterTransportType.simulatorMock.displayName(for: lang)
        }

        let data = ReceiptTemplateEngine.buildTestPageESCPOS(
            printerName: endpoint.name,
            endpointSummary: summary,
            settings: settings
        )
        await executePrintJob(
            name: L10n.pick(en: "TM-m30 Test Page", de: "TM-m30 Testseite", ru: "Тест-страница TM-m30", language: lang),
            data: data,
            modeLabel: L10n.pick(en: "Test Page", de: "Testseite", ru: "Тест-страница", language: lang),
            iconName: "doc.plaintext",
            previewSnippet: summary,
            recordInHistory: true
        )
    }

    public func kickCashDrawer() async {
        guard !isPrinting else { return }
        lastErrorMessage = nil
        if !(await ensureConnectedForPrinting()) {
            return
        }

        let currentSettings = settings
        let data = ESCPOSBuilder.build(paperWidth: currentSettings.paperWidth) { builder in
            builder.initialize()
            builder.openCashDrawer(pin: currentSettings.cashDrawerPin)
        }
        await executePrintJob(
            name: L10n.pick(en: "Cash Drawer Kick", de: "Kassenschublade öffnen", ru: "Открыть денежный ящик", language: currentSettings.appLanguage),
            data: data
        )
    }

    // MARK: - Custom Presets

    public func saveCurrentAsPreset(customName: String? = nil) {
        let lang = settings.appLanguage
        let trimmedOverride = customName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let payload: SavedPresetPayload
        let defaultName: String

        switch selectedMode {
        case .note:
            payload = .quickNote(QuickNotePresetData(
                title: quickNote.title,
                body: quickNote.body,
                includeTimestamp: quickNote.includeTimestamp
            ))
            defaultName = quickNote.title.isEmpty ? L10n.t(.modeNote, lang) : quickNote.title

        case .qrLabel:
            payload = .qrLabel(QRLabelPresetData(
                headline: qrLabelModel.headline,
                subtitle: qrLabelModel.subtitle,
                kindRawValue: qrLabelModel.kind.rawValue,
                wifiSSID: qrLabelModel.wifiSSID,
                wifiPassword: qrLabelModel.wifiPassword,
                wifiSecurity: qrLabelModel.wifiSecurity,
                wifiHidden: qrLabelModel.wifiHidden,
                textOrURL: qrLabelModel.textOrURL,
                vcardName: qrLabelModel.vcardName,
                vcardOrg: qrLabelModel.vcardOrg,
                vcardPhone: qrLabelModel.vcardPhone,
                vcardEmail: qrLabelModel.vcardEmail,
                vcardWebsite: qrLabelModel.vcardWebsite,
                barcodePayload: qrLabelModel.barcodePayload,
                barcodeSymbology: qrLabelModel.barcodeSymbology,
                footer: qrLabelModel.footer
            ))
            defaultName = qrLabelModel.headline.isEmpty ? L10n.t(.modeQRLabel, lang) : qrLabelModel.headline

        case .templates:
            payload = .template(templateDocument)
            defaultName = templateDocument.title.isEmpty ? templateDocument.kind.title(for: lang) : templateDocument.title

        case .creative:
            switch selectedCreativeTool {
            case .banner:
                payload = .banner(bannerDocument)
                defaultName = bannerDocument.text.isEmpty ? L10n.t(.toolBanner, lang) : bannerDocument.text
            case .labels:
                payload = .label(labelDocument)
                defaultName = labelDocument.kind.displayName(for: lang)
            default:
                showToast(L10n.pick(
                    en: "Save presets from Notes, QR, Templates, Banners, or Labels.",
                    de: "Vorlagen können aus Notizen, QR, Vorlagen, Bannern oder Etiketten gespeichert werden.",
                    ru: "Сохранять пресеты можно из заметок, QR, шаблонов, баннеров и этикеток.",
                    language: lang
                ))
                HapticEngine.warning()
                return
            }

        case .photo:
            showToast(L10n.pick(
                en: "Save presets from Notes, QR, Templates, Banners, or Labels.",
                de: "Vorlagen können aus Notizen, QR, Vorlagen, Bannern oder Etiketten gespeichert werden.",
                ru: "Сохранять пресеты можно из заметок, QR, шаблонов, баннеров и этикеток.",
                language: lang
            ))
            HapticEngine.warning()
            return
        }

        let name = trimmedOverride.isEmpty ? defaultName : trimmedOverride
        let preset = SavedPrintPreset(name: name, payload: payload)
        savedPresets = CustomPresetStore.upsert(preset)
        showToast(L10n.pick(
            en: "Saved preset \"\(name)\"",
            de: "Vorlage \"\(name)\" gespeichert",
            ru: "Пресет «\(name)» сохранён",
            language: lang
        ))
        HapticEngine.success()
    }

    public func applyPreset(_ preset: SavedPrintPreset) {
        let lang = settings.appLanguage
        switch preset.payload {
        case .quickNote(let noteData):
            quickNote = QuickNoteModel(
                title: noteData.title,
                body: noteData.body,
                includeTimestamp: noteData.includeTimestamp
            )
            selectedMode = .note

        case .qrLabel(let qrData):
            var updated = QRLabelModel()
            updated.headline = qrData.headline
            updated.subtitle = qrData.subtitle
            updated.kind = QRLabelModel.LabelKind(rawValue: qrData.kindRawValue) ?? .wifi
            updated.wifiSSID = qrData.wifiSSID
            updated.wifiPassword = qrData.wifiPassword
            updated.wifiSecurity = qrData.wifiSecurity
            updated.wifiHidden = qrData.wifiHidden
            updated.textOrURL = qrData.textOrURL
            updated.vcardName = qrData.vcardName
            updated.vcardOrg = qrData.vcardOrg
            updated.vcardPhone = qrData.vcardPhone
            updated.vcardEmail = qrData.vcardEmail
            updated.vcardWebsite = qrData.vcardWebsite
            updated.barcodePayload = qrData.barcodePayload
            updated.barcodeSymbology = qrData.barcodeSymbology
            updated.footer = qrData.footer
            qrLabelModel = updated
            selectedMode = .qrLabel

        case .template(let doc):
            templateDocument = doc
            selectedMode = .templates

        case .banner(let doc):
            bannerDocument = doc
            selectedMode = .creative
            selectedCreativeTool = .banner

        case .label(let doc):
            labelDocument = doc
            selectedMode = .creative
            selectedCreativeTool = .labels
        }

        showToast(L10n.pick(
            en: "Loaded preset \"\(preset.name)\"",
            de: "Vorlage \"\(preset.name)\" geladen",
            ru: "Пресет «\(preset.name)» загружен",
            language: lang
        ))
        HapticEngine.impactLight()
    }

    public func renamePreset(id: UUID, to newName: String) {
        savedPresets = CustomPresetStore.rename(id: id, to: newName)
        HapticEngine.impactLight()
    }

    public func duplicatePreset(id: UUID) {
        savedPresets = CustomPresetStore.duplicate(id: id)
        HapticEngine.impactLight()
    }

    public func togglePinPreset(id: UUID) {
        savedPresets = CustomPresetStore.togglePinned(id: id)
        HapticEngine.impactLight()
    }

    public func deletePreset(id: UUID) {
        savedPresets = CustomPresetStore.delete(id: id)
        HapticEngine.impactLight()
    }

    public func exportPresetsJSON() -> Data? {
        try? CustomPresetStore.exportJSONData(savedPresets)
    }

    @discardableResult
    public func importPresetsJSON(_ data: Data) -> Int {
        let beforeCount = savedPresets.count
        do {
            savedPresets = try CustomPresetStore.importJSONData(data)
            let added = max(0, savedPresets.count - beforeCount)
            showToast(L10n.pick(
                en: "Imported \(added) preset\(added == 1 ? "" : "s")",
                de: "\(added) Vorlage\(added == 1 ? "" : "n") importiert",
                ru: "Импортировано пресетов: \(added)",
                language: settings.appLanguage
            ))
            HapticEngine.success()
            return added
        } catch {
            lastErrorMessage = error.localizedDescription
            HapticEngine.error()
            return 0
        }
    }

    // MARK: - Print Cart & Batch Execution

    public func addCurrentDocumentToCart() async {
        lastErrorMessage = nil
        do {
            guard let built = try await buildCurrentStudioJob(includeTrailingCut: true) else {
                return
            }
            let itemID = UUID()
            let item = PrintCartItem(
                id: itemID,
                title: built.name,
                modeLabel: built.modeLabel,
                iconName: built.iconName,
                previewSnippet: built.previewSnippet,
                paperWidth: built.paperWidth,
                copies: min(max(printCopies, 1), 10),
                payloadFileName: "\(itemID.uuidString).bin"
            )
            cartItems = PrintCartStore.enqueue(item: item, payload: built.data)
            cartItemStatuses[itemID] = .queued
            showToast(L10n.pick(
                en: "Added \"\(built.name)\" to cart",
                de: "\"\(built.name)\" zum Stapel hinzugefügt",
                ru: "Добавлено в очередь: «\(built.name)»",
                language: settings.appLanguage
            ))
            HapticEngine.success()
        } catch {
            lastErrorMessage = error.localizedDescription
            HapticEngine.error()
        }
    }

    public func updateCartCopies(id: UUID, copies: Int) {
        cartItems = PrintCartStore.updateCopies(id: id, copies: copies)
        HapticEngine.impactLight()
    }

    public func moveCartItems(fromOffsets: IndexSet, toOffset: Int) {
        cartItems = PrintCartStore.move(fromOffsets: fromOffsets, toOffset: toOffset)
    }

    public func removeCartItem(id: UUID) {
        cartItems = PrintCartStore.remove(id: id)
        cartItemStatuses.removeValue(forKey: id)
        if cartPausedItemID == id {
            cartPausedItemID = nil
            cartPausedErrorMessage = nil
        }
        HapticEngine.impactLight()
    }

    public func clearCart() {
        PrintCartStore.clear()
        cartItems = []
        cartItemStatuses = [:]
        cartCurrentItemID = nil
        cartPausedItemID = nil
        cartPausedErrorMessage = nil
        isPrintingCart = false
        HapticEngine.impactLight()
    }

    public func startBatchCartPrint() async {
        guard !isPrintingCart, !isPrinting, !cartItems.isEmpty else { return }
        lastErrorMessage = nil
        cartPausedItemID = nil
        cartPausedErrorMessage = nil
        cartCancelRequested = false

        if !(await ensureConnectedForPrinting()) {
            return
        }

        for item in cartItems {
            cartItemStatuses[item.id] = .queued
        }
        await runCartBatch(startingAt: 0)
    }

    public func retryPausedCartItem() async {
        guard let pausedID = cartPausedItemID,
              let index = cartItems.firstIndex(where: { $0.id == pausedID }) else {
            return
        }
        cartPausedItemID = nil
        cartPausedErrorMessage = nil
        cartCancelRequested = false

        if !(await ensureConnectedForPrinting()) {
            return
        }
        await runCartBatch(startingAt: index)
    }

    public func skipPausedCartItem() async {
        guard let pausedID = cartPausedItemID,
              let index = cartItems.firstIndex(where: { $0.id == pausedID }) else {
            return
        }
        cartItemStatuses[pausedID] = .failed
        cartPausedItemID = nil
        cartPausedErrorMessage = nil
        cartCancelRequested = false

        let nextIndex = index + 1
        guard nextIndex < cartItems.count else {
            isPrintingCart = false
            cartCurrentItemID = nil
            showToast(L10n.pick(
                en: "Batch print finished",
                de: "Stapeldruck abgeschlossen",
                ru: "Пакетная печать завершена",
                language: settings.appLanguage
            ))
            return
        }

        if !(await ensureConnectedForPrinting()) {
            return
        }
        await runCartBatch(startingAt: nextIndex)
    }

    public func cancelBatchCartPrint() {
        cartCancelRequested = true
        isPrintingCart = false
        cartCurrentItemID = nil
        cartPausedItemID = nil
        cartPausedErrorMessage = nil
        showToast(L10n.pick(
            en: "Batch print canceled",
            de: "Stapeldruck abgebrochen",
            ru: "Пакетная печать отменена",
            language: settings.appLanguage
        ))
        HapticEngine.impactLight()
    }

    private func runCartBatch(startingAt startIndex: Int) async {
        let lang = settings.appLanguage
        let snapshotItems = cartItems
        guard startIndex < snapshotItems.count else { return }

        isPrintingCart = true
        isPrinting = true
        var completedCount = snapshotItems[..<startIndex].filter { cartItemStatuses[$0.id] == .done }.count

        for index in startIndex..<snapshotItems.count {
            if cartCancelRequested {
                break
            }

            let item = snapshotItems[index]
            cartCurrentItemID = item.id
            cartItemStatuses[item.id] = .printing

            guard let rawData = PrintCartStore.loadPayload(for: item) else {
                cartItemStatuses[item.id] = .failed
                cartPausedItemID = item.id
                cartPausedErrorMessage = L10n.pick(
                    en: "Missing print data for \"\(item.title)\".",
                    de: "Druckdaten für \"\(item.title)\" fehlen.",
                    ru: "Данные печати для «\(item.title)» не найдены.",
                    language: lang
                )
                cartCurrentItemID = nil
                isPrintingCart = false
                isPrinting = false
                activeJobProgress = nil
                HapticEngine.error()
                return
            }

            let copies = min(max(item.copies, 1), 10)
            let isLastItem = (index == snapshotItems.count - 1)
            var payloadToSend = Data()

            if cartCutMode == .cutAfterEach {
                if copies > 1 {
                    payloadToSend = ESCPOSBuilder.buildCopies(copies: copies, paperWidth: item.paperWidth) { builder in
                        builder.raw(rawData)
                    }
                } else {
                    payloadToSend = rawData
                }
            } else {
                let stripped = Self.stripTrailingCutCommand(from: rawData)
                let separator = PrintCartStore.buildContinuousSeparatorESCPOS(paperWidth: item.paperWidth)
                for copyIndex in 0..<copies {
                    payloadToSend.append(stripped)
                    let isLastCopyOfBatch = isLastItem && (copyIndex == copies - 1)
                    if !isLastCopyOfBatch {
                        payloadToSend.append(separator)
                    }
                }
                if isLastItem && settings.autoCut {
                    let currentSettings = settings
                    let trailingCut = ESCPOSBuilder.build(paperWidth: item.paperWidth) { builder in
                        builder.feed(lines: max(currentSettings.extraFeedLinesBeforeCut, 2))
                        builder.cut(mode: currentSettings.cutMode, feedMotionUnits: 0)
                    }
                    payloadToSend.append(trailingCut)
                }
            }

            activeJobProgress = PrintJobProgress(jobName: item.title, bytesSent: 0, totalBytes: payloadToSend.count)

            do {
                try await connectionManager.sendPrintJob(name: item.title, data: payloadToSend) { [weak self] progress in
                    Task { @MainActor [weak self] in
                        self?.activeJobProgress = progress
                    }
                }
                cartItemStatuses[item.id] = .done
                completedCount += 1
                PrintHistoryStore.recordJob(
                    title: copies > 1 ? "\(item.title) (\(copies)×)" : item.title,
                    modeLabel: item.modeLabel,
                    iconName: item.iconName,
                    paperWidth: item.paperWidth,
                    previewSnippet: item.previewSnippet,
                    data: payloadToSend
                )
                printHistory = PrintHistoryStore.loadEntries()
            } catch {
                cartItemStatuses[item.id] = .failed
                cartPausedItemID = item.id
                cartPausedErrorMessage = error.localizedDescription
                cartCurrentItemID = nil
                isPrintingCart = false
                isPrinting = false
                activeJobProgress = nil
                HapticEngine.error()
                return
            }
        }

        isPrintingCart = false
        isPrinting = false
        activeJobProgress = nil
        cartCurrentItemID = nil

        if !cartCancelRequested && cartPausedItemID == nil {
            showToast(L10n.pick(
                en: "Printed \(completedCount) cart job\(completedCount == 1 ? "" : "s")",
                de: "\(completedCount) Stapelauftrag\(completedCount == 1 ? "" : "e") gedruckt",
                ru: "Напечатано заданий из очереди: \(completedCount)",
                language: lang
            ))
            HapticEngine.success()
        }
    }

    public func sendRawHardwareMacro(name: String, data: Data) async {
        guard !isPrinting else { return }
        lastErrorMessage = nil
        if !(await ensureConnectedForPrinting()) {
            return
        }
        await executePrintJob(name: name, data: data, recordInHistory: false)
    }

    // MARK: - Print History

    public func reprintHistoryEntry(_ entry: PrintHistoryEntry) async {
        guard !isPrinting else { return }
        lastErrorMessage = nil
        guard let data = PrintHistoryStore.loadPayloadData(for: entry) else {
            lastErrorMessage = L10n.pick(
                en: "Saved print data for \"\(entry.title)\" is no longer available.",
                de: "Gespeicherte Druckdaten für \"\(entry.title)\" sind nicht mehr verfügbar.",
                ru: "Сохранённые данные печати для «\(entry.title)» больше недоступны.",
                language: settings.appLanguage
            )
            HapticEngine.error()
            return
        }
        if !(await ensureConnectedForPrinting()) {
            return
        }
        await executePrintJob(name: entry.title, data: data, recordInHistory: false)
    }

    public func deleteHistoryEntry(_ entry: PrintHistoryEntry) {
        PrintHistoryStore.delete(id: entry.id)
        printHistory = PrintHistoryStore.loadEntries()
        HapticEngine.impactLight()
    }

    public func clearPrintHistory() {
        PrintHistoryStore.clearAll()
        printHistory = []
        showToast(L10n.pick(
            en: "Print history cleared",
            de: "Druckverlauf gelöscht",
            ru: "История печати очищена",
            language: settings.appLanguage
        ))
        HapticEngine.impactLight()
    }

    // MARK: - Clipboard Import

    @discardableResult
    public func importFromClipboard() -> String {
        let lang = settings.appLanguage
        switch ClipboardPrintHelper.inspectClipboard() {
        #if canImport(UIKit)
        case .image(let image):
            photoModel.sourceImage = image
            photoModel.isPhotoboothMode = false
            photoModel.previewImage = nil
            photoModel.caption = L10n.pick(en: "Clipboard Photo", de: "Foto aus Zwischenablage", ru: "Фото из буфера", language: lang)
            selectedMode = .photo
            let message = L10n.pick(
                en: "Imported photo from clipboard",
                de: "Foto aus Zwischenablage eingefügt",
                ru: "Фото импортировано из буфера",
                language: lang
            )
            showToast(message)
            HapticEngine.success()
            return message
        #endif

        case .url(let url):
            qrLabelModel.kind = .url
            qrLabelModel.headline = url.host ?? L10n.pick(en: "Clipboard Link", de: "Link aus Zwischenablage", ru: "Ссылка из буфера", language: lang)
            qrLabelModel.textOrURL = url.absoluteString
            selectedMode = .qrLabel
            let message = L10n.pick(
                en: "Imported URL as QR label",
                de: "Link als QR-Etikett übernommen",
                ru: "Ссылка импортирована как QR-метка",
                language: lang
            )
            showToast(message)
            HapticEngine.success()
            return message

        case .text(let text):
            if let classified = ClipboardDetector.classify(text),
               case .wifi(let ssid, let password, let security, let hidden) = classified {
                qrLabelModel.kind = .wifi
                qrLabelModel.wifiSSID = ssid
                qrLabelModel.wifiPassword = password
                switch security.uppercased() {
                case "WEP":
                    qrLabelModel.wifiSecurity = .wep
                case "NOPASS":
                    qrLabelModel.wifiSecurity = .none
                default:
                    qrLabelModel.wifiSecurity = .wpa
                }
                qrLabelModel.wifiHidden = hidden
                selectedMode = .qrLabel
                let message = L10n.pick(
                    en: "Imported Wi-Fi \"\(ssid)\" as QR label",
                    de: "WLAN \"\(ssid)\" als QR-Etikett übernommen",
                    ru: "Wi-Fi «\(ssid)» импортирован как QR-метка",
                    language: lang
                )
                showToast(message)
                HapticEngine.success()
                return message
            }
            quickNote.title = L10n.pick(en: "Clipboard Note", de: "Notiz aus Zwischenablage", ru: "Заметка из буфера", language: lang)
            quickNote.body = text
            selectedMode = .note
            let message = L10n.pick(
                en: "Imported note from clipboard",
                de: "Text aus Zwischenablage eingefügt",
                ru: "Текст импортирован из буфера",
                language: lang
            )
            showToast(message)
            HapticEngine.success()
            return message

        case .empty:
            let message = L10n.pick(
                en: "Clipboard is empty",
                de: "Zwischenablage ist leer",
                ru: "Буфер обмена пуст",
                language: lang
            )
            showToast(message)
            HapticEngine.warning()
            return message
        }
    }

    private func ensureConnectedForPrinting() async -> Bool {
        if case .connected = connectionState {
            return true
        }
        if settings.useSimulatorMock {
            await connect(to: .simulatorMock)
            if case .connected = connectionState {
                return true
            }
            return false
        }
        if let savedLast = SharedAppGroupStore.loadLastPrinter() {
            await connect(to: savedLast)
            if case .connected = connectionState {
                return true
            }
            return false
        }
        lastErrorMessage = L10n.pick(
            en: "No printer connected. Open Printers to pair or enable Simulator Mock.",
            de: "Kein Drucker verbunden. Öffne Drucker zum Koppeln oder aktiviere die Simulation.",
            ru: "Принтер не подключён. Откройте «Принтеры» или включите эмулятор.",
            language: settings.appLanguage
        )
        showPrintersSheet = true
        HapticEngine.warning()
        return false
    }

    private func executePrintJob(
        name: String,
        data: Data,
        modeLabel: String = "Print",
        iconName: String = "printer",
        previewSnippet: String = "",
        recordInHistory: Bool = false
    ) async {
        isPrinting = true
        activeJobProgress = PrintJobProgress(jobName: name, bytesSent: 0, totalBytes: data.count)
        HapticEngine.impactMedium()

        do {
            try await connectionManager.sendPrintJob(name: name, data: data) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.activeJobProgress = progress
                }
            }
            isPrinting = false
            activeJobProgress = nil
            if recordInHistory {
                PrintHistoryStore.recordJob(
                    title: name,
                    modeLabel: modeLabel,
                    iconName: iconName,
                    paperWidth: settings.paperWidth,
                    previewSnippet: previewSnippet,
                    data: data
                )
                printHistory = PrintHistoryStore.loadEntries()
            }
            showToast(L10n.pick(
                en: "Printed \"\(name)\"",
                de: "Gedruckt: \"\(name)\"",
                ru: "Напечатано: «\(name)»",
                language: settings.appLanguage
            ))
            HapticEngine.success()
        } catch {
            isPrinting = false
            activeJobProgress = nil
            lastErrorMessage = error.localizedDescription
            HapticEngine.error()
        }
    }

    // MARK: - Discovery & Favorites

    public func refreshDiscovery() async {
        discoveredBluetoothPrinters = await discoveryService.discoverBluetoothAccessories()
        savedFavorites = await discoveryService.loadFavorites()
        await discoveryService.startBonjourDiscovery { [weak self] printers in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.discoveredLANPrinters = self.mergeEndpoints(
                    existing: self.discoveredLANPrinters,
                    incoming: printers
                )
            }
        }
    }

    public func runSubnetScan() async {
        guard !isScanningSubnet else { return }
        isScanningSubnet = true
        subnetScanProgress = 0.0
        HapticEngine.impactLight()

        let found = await discoveryService.scanLocalSubnet(port: 9100) { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.subnetScanProgress = progress
            }
        }

        discoveredLANPrinters = mergeEndpoints(existing: discoveredLANPrinters, incoming: found)
        subnetScanProgress = 1.0
        isScanningSubnet = false

        if found.isEmpty {
            showToast(L10n.pick(
                en: "No TCP 9100 printers responded on this Wi-Fi",
                de: "Keine TCP-9100-Drucker in diesem WLAN gefunden",
                ru: "В этой сети Wi-Fi нет принтеров TCP 9100",
                language: settings.appLanguage
            ))
        } else {
            showToast(L10n.pick(
                en: "Found \(found.count) LAN printer\(found.count == 1 ? "" : "s")",
                de: "\(found.count) LAN-Drucker gefunden",
                ru: "Найдено LAN-принтеров: \(found.count)",
                language: settings.appLanguage
            ))
            HapticEngine.success()
        }
    }

    public func addManualPrinter(name: String, host: String, port: UInt16) async {
        lastErrorMessage = nil
        do {
            let endpoint = try await discoveryService.validateManualEndpoint(
                name: name,
                host: host,
                port: port
            )
            discoveredLANPrinters = mergeEndpoints(existing: discoveredLANPrinters, incoming: [endpoint])
            if !savedFavorites.contains(where: { $0.id == endpoint.id }) {
                savedFavorites.append(endpoint)
                await discoveryService.saveFavorites(savedFavorites)
            }
            await connect(to: endpoint)
        } catch {
            lastErrorMessage = error.localizedDescription
            HapticEngine.error()
        }
    }

    public func toggleFavorite(_ endpoint: PrinterEndpoint) {
        if let index = savedFavorites.firstIndex(where: { $0.id == endpoint.id }) {
            savedFavorites.remove(at: index)
        } else {
            savedFavorites.append(endpoint)
        }
        let snapshot = savedFavorites
        Task { [discoveryService] in
            await discoveryService.saveFavorites(snapshot)
        }
        HapticEngine.impactLight()
    }

    public func deleteFavorite(_ endpoint: PrinterEndpoint) {
        savedFavorites.removeAll { $0.id == endpoint.id }
        let snapshot = savedFavorites
        Task { [discoveryService] in
            await discoveryService.saveFavorites(snapshot)
        }
        HapticEngine.impactLight()
    }

    // MARK: - Diagnostics

    public func runDiagnostics() async {
        guard !isRunningDiagnostics else { return }
        isRunningDiagnostics = true
        let target = activeEndpoint ?? SharedAppGroupStore.loadLastPrinter()
        let results = await diagnosticsService.runDiagnostics(targetEndpoint: target)
        diagnosticsResults = results
        isRunningDiagnostics = false
        HapticEngine.impactLight()
    }

    // MARK: - Deep Links & Share Extension Handoff

    public func handleIncomingURL(_ url: URL) {
        guard let action = GlassPrintDeepLink.parse(url) else { return }
        let lang = settings.appLanguage

        switch action {
        case .share:
            Task { @MainActor [weak self] in
                await self?.consumePendingSharedPayloadIfNeeded()
            }

        case .setup:
            openSetupFlow()

        case .feed(let cutMode):
            if settings.allowAutoPrintFromLinks {
                Task { @MainActor [weak self] in
                    await self?.feedAndCut(mode: cutMode)
                }
            } else {
                showToast(L10n.pick(
                    en: "Enable auto-print in Settings → Shortcuts to feed via links.",
                    de: "Aktiviere den automatischen Druck unter Einstellungen → Kurzbefehle.",
                    ru: "Включите автопечать в Настройках → Быстрые команды.",
                    language: lang
                ))
            }

        case .note(let title, let text, let includeTimestamp, let autoPrint, let enqueue):
            if let title { quickNote.title = title }
            quickNote.body = text
            if let includeTimestamp { quickNote.includeTimestamp = includeTimestamp }
            selectedMode = .note
            handleDeepLinkExecution(
                loadedMessage: L10n.pick(en: "Loaded shared note", de: "Geteilte Notiz geladen", ru: "Заметка загружена", language: lang),
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        case .qr(let headline, let data, let footer, let autoPrint, let enqueue):
            qrLabelModel.kind = .text
            if let headline { qrLabelModel.headline = headline }
            qrLabelModel.textOrURL = data
            if let footer { qrLabelModel.footer = footer }
            selectedMode = .qrLabel
            handleDeepLinkExecution(
                loadedMessage: L10n.pick(en: "Loaded QR label", de: "QR-Etikett geladen", ru: "QR-метка загружена", language: lang),
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        case .banner(let text, let subtitle, let autoPrint, let enqueue):
            bannerDocument.text = text
            if let subtitle { bannerDocument.subtitle = subtitle }
            selectedMode = .creative
            selectedCreativeTool = .banner
            handleDeepLinkExecution(
                loadedMessage: L10n.pick(en: "Loaded banner", de: "Banner geladen", ru: "Баннер загружен", language: lang),
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        case .fortune(let autoPrint, let enqueue):
            calendarFunModel.kind = .fortuneSlip
            calendarFunModel.currentFortune = ThermalCalendarEngine.randomFortune(language: lang)
            selectedMode = .creative
            selectedCreativeTool = .calendarFun
            handleDeepLinkExecution(
                loadedMessage: L10n.pick(en: "Loaded fortune slip", de: "Glückszettel geladen", ru: "Предсказание загружено", language: lang),
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        case .puzzle(let kindRawValue, let autoPrint, let enqueue):
            if let raw = kindRawValue?.lowercased() {
                if let matched = PuzzleKind.allCases.first(where: { $0.rawValue.lowercased() == raw }) {
                    puzzleModel.kind = matched
                } else if raw == "sudoku" {
                    puzzleModel.kind = .sudoku4x4
                }
            }
            puzzleModel.currentPuzzle = ThermalPuzzleEngine.generate(
                kind: puzzleModel.kind,
                difficulty: puzzleModel.difficulty,
                theme: puzzleModel.theme,
                customWords: parseCustomWords(puzzleModel.customWordsText),
                paperWidth: settings.paperWidth,
                language: lang
            )
            selectedMode = .creative
            selectedCreativeTool = .puzzle
            handleDeepLinkExecution(
                loadedMessage: L10n.pick(en: "Loaded puzzle", de: "Rätsel geladen", ru: "Головоломка загружена", language: lang),
                autoPrint: autoPrint,
                enqueue: enqueue
            )
        }
    }

    private func handleDeepLinkExecution(loadedMessage: String, autoPrint: Bool, enqueue: Bool) {
        if enqueue {
            Task { @MainActor [weak self] in
                await self?.addCurrentDocumentToCart()
            }
            return
        }
        if autoPrint {
            if settings.allowAutoPrintFromLinks {
                Task { @MainActor [weak self] in
                    await self?.printCurrentStudioDocument()
                }
            } else {
                showToast(L10n.pick(
                    en: "\(loadedMessage) (auto-print disabled in Settings → Shortcuts)",
                    de: "\(loadedMessage) (Auto-Druck in Einstellungen → Kurzbefehle aus)",
                    ru: "\(loadedMessage) (автопечать выкл. в Настройках → Команды)",
                    language: settings.appLanguage
                ))
            }
            return
        }
        showToast(loadedMessage)
    }

    public func consumePendingSharedPayloadIfNeeded() async {
        guard let payload = SharedAppGroupStore.consumePendingPayload() else {
            return
        }

        switch payload.kind {
        case .text:
            selectedMode = .note
            quickNote.title = payload.title.isEmpty
                ? L10n.pick(en: "Shared Note", de: "Geteilte Notiz", ru: "Общая заметка", language: settings.appLanguage)
                : payload.title
            quickNote.body = payload.textContent ?? ""
            showToast(L10n.pick(
                en: "Loaded shared note",
                de: "Geteilte Notiz geladen",
                ru: "Заметка загружена",
                language: settings.appLanguage
            ))

        case .url:
            selectedMode = .qrLabel
            qrLabelModel.kind = .url
            qrLabelModel.headline = payload.title.isEmpty
                ? L10n.pick(en: "Shared Link", de: "Geteilter Link", ru: "Общая ссылка", language: settings.appLanguage)
                : payload.title
            qrLabelModel.textOrURL = payload.textContent ?? ""
            showToast(L10n.pick(
                en: "Loaded shared URL as QR label",
                de: "Geteilte URL als QR-Etikett geladen",
                ru: "Ссылка загружена как QR-метка",
                language: settings.appLanguage
            ))

        case .imageData:
            #if canImport(UIKit)
            guard let data = payload.binaryData, let image = UIImage(data: data) else {
                lastErrorMessage = L10n.pick(
                    en: "The shared image could not be decoded.",
                    de: "Das geteilte Bild konnte nicht dekodiert werden.",
                    ru: "Не удалось декодировать полученное изображение.",
                    language: settings.appLanguage
                )
                HapticEngine.error()
                return
            }
            selectedMode = .photo
            photoModel.sourceImage = image
            photoModel.caption = payload.title
            let paperWidth = settings.paperWidth
            let algorithm = photoModel.ditheringAlgorithm
            let adjustments = effectiveImageAdjustments(photoModel.adjustments)
            let preview = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let bitmap = UIImageRasterBridge.makeDitheredBitmap(
                    from: image,
                    paperWidth: paperWidth,
                    algorithm: algorithm,
                    options: adjustments
                ) else {
                    return nil
                }
                return UIImageRasterBridge.makePreviewImage(from: bitmap)
            }.value
            photoModel.previewImage = preview
            showToast(L10n.pick(
                en: "Loaded shared photo",
                de: "Geteiltes Foto geladen",
                ru: "Фото загружено",
                language: settings.appLanguage
            ))
            #else
            lastErrorMessage = "Shared images require UIKit."
            #endif

        case .pdfData:
            #if canImport(UIKit)
            guard let data = payload.binaryData else {
                lastErrorMessage = L10n.pick(
                    en: "The shared PDF contained no data.",
                    de: "Das geteilte PDF enthält keine Daten.",
                    ru: "Полученный PDF не содержит данных.",
                    language: settings.appLanguage
                )
                HapticEngine.error()
                return
            }
            let paperWidth = settings.paperWidth
            let algorithm = settings.defaultDithering
            let pdfAdjustments = effectiveImageAdjustments(.init())
            let rendered = await Task.detached(priority: .userInitiated) { () -> (UIImage?, Int) in
                #if canImport(PDFKit)
                let totalCount = PDFDocument(data: data)?.pageCount ?? 1
                #else
                let totalCount = 1
                #endif
                let pages = UIImageRasterBridge.renderPDFPages(
                    from: data,
                    paperWidth: paperWidth,
                    maxPages: 1
                )
                guard let firstPage = pages.first else {
                    return (nil, totalCount)
                }
                let bitmap = DitheringEngine.dither(firstPage, algorithm: algorithm, options: pdfAdjustments)
                let preview = UIImageRasterBridge.makePreviewImage(from: bitmap)
                return (preview, totalCount)
            }.value

            guard let previewImage = rendered.0 else {
                lastErrorMessage = L10n.pick(
                    en: "The shared PDF could not be rasterized.",
                    de: "Das geteilte PDF konnte nicht gerastert werden.",
                    ru: "Не удалось растеризовать полученный PDF.",
                    language: settings.appLanguage
                )
                HapticEngine.error()
                return
            }
            selectedMode = .photo
            photoModel.sourceImage = previewImage
            photoModel.previewImage = previewImage
            photoModel.ditheringAlgorithm = .threshold
            photoModel.caption = payload.title
            if rendered.1 > 1 {
                showToast(L10n.pick(
                    en: "Loaded PDF page 1 of \(rendered.1)",
                    de: "PDF-Seite 1 von \(rendered.1) geladen",
                    ru: "Загружена стр. 1 из \(rendered.1) PDF",
                    language: settings.appLanguage
                ))
            } else {
                showToast(L10n.pick(
                    en: "Loaded shared PDF",
                    de: "Geteiltes PDF geladen",
                    ru: "PDF загружен",
                    language: settings.appLanguage
                ))
            }
            #else
            lastErrorMessage = "Shared PDFs require UIKit."
            #endif
        }

        HapticEngine.success()
    }

    // MARK: - Helpers

    private static func cachedMediumDateFormatter(for language: AppLanguage) -> DateFormatter {
        if let cached = mediumDateFormatters[language] {
            return cached
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        mediumDateFormatters[language] = formatter
        return formatter
    }

    private static func defaultCalendarTitle(for language: AppLanguage) -> String {
        L10n.pick(en: "Monthly Calendar", de: "Monatskalender", ru: "Календарь на месяц", language: language)
    }

    private static func defaultWeekTitle(for language: AppLanguage) -> String {
        L10n.pick(en: "This Week", de: "Diese Woche", ru: "Эта неделя", language: language)
    }

    private static func stripTrailingCutCommand(from data: Data) -> Data {
        guard data.count >= 4 else { return data }
        let bytes = [UInt8](data)
        let count = bytes.count
        if bytes[count - 4] == 0x1D,
           bytes[count - 3] == 0x56,
           (bytes[count - 2] == 0x41 || bytes[count - 2] == 0x42) {
            return Data(bytes.dropLast(4))
        }
        return data
    }

    private func parseCustomWords(_ raw: String) -> [String] {
        raw
            .components(separatedBy: CharacterSet(charactersIn: ",;\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func effectiveImageAdjustments(_ base: ImageAdjustmentOptions) -> ImageAdjustmentOptions {
        var adjusted = base
        adjusted.gamma = base.gamma * settings.printDarkness.gammaValue
        return adjusted
    }

    private func mergeEndpoints(
        existing: [PrinterEndpoint],
        incoming: [PrinterEndpoint]
    ) -> [PrinterEndpoint] {
        var result = existing
        for endpoint in incoming {
            if let index = result.firstIndex(where: { $0.id == endpoint.id }) {
                result[index] = endpoint
            } else {
                result.append(endpoint)
            }
        }
        return result
    }

    private func showToast(_ message: String) {
        statusToastMessage = message
        toastClearTask?.cancel()
        toastClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            if self?.statusToastMessage == message {
                self?.statusToastMessage = nil
            }
        }
    }
}
