import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(PDFKit)
import PDFKit
#endif

/// Central observable application state coordinating printing, discovery, diagnostics, and studio modes.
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
    public var printCopies: Int = 1
    public var printHistory: [PrintHistoryEntry] = []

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

    // MARK: - Core Services

    private let connectionManager: PrinterConnectionManager
    private let discoveryService: PrinterDiscoveryService
    private let diagnosticsService: PrinterDiagnosticsService
    private var toastClearTask: Task<Void, Never>?

    public init() {
        let loadedSettings = SharedAppGroupStore.loadSettings()
        let setupCompleted = SharedAppGroupStore.hasCompletedSetup()
        self.settings = loadedSettings
        self.hasCompletedSetup = setupCompleted
        self.showSetupFlow = !setupCompleted
        self.printHistory = PrintHistoryStore.loadEntries()
        self.connectionManager = PrinterConnectionManager(settings: loadedSettings)
        self.discoveryService = PrinterDiscoveryService(userDefaultsSuiteName: SharedAppGroupStore.activeUserDefaultsSuiteName)
        self.diagnosticsService = PrinterDiagnosticsService()

        let initialLanguage = loadedSettings.appLanguage
        if initialLanguage != .english {
            self.quickNote = QuickNoteModel.defaultNote(for: initialLanguage)
            self.bannerDocument = BannerDocument.defaultDocument(for: initialLanguage)
            self.puzzleModel.currentPuzzle = ThermalPuzzleEngine.generate(
                kind: self.puzzleModel.kind,
                difficulty: self.puzzleModel.difficulty,
                theme: self.puzzleModel.theme,
                paperWidth: loadedSettings.paperWidth,
                seed: self.puzzleModel.currentPuzzle.seed,
                language: initialLanguage
            )
            self.calendarFunModel.currentFortune = ThermalCalendarEngine.randomFortune(language: initialLanguage)
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.autoDetectAndConnectIfAvailable()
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

    public func printCurrentStudioDocument() async {
        guard !isPrinting else { return }
        lastErrorMessage = nil

        if !(await ensureConnectedForPrinting()) {
            return
        }

        do {
            let currentSettings = settings
            let copies = min(max(printCopies, 1), 10)
            let jobName: String
            let modeLabel: String
            let iconName: String
            let previewSnippet: String
            let singlePayload: Data

            switch selectedMode {
            case .note:
                jobName = quickNote.title.isEmpty ? "Quick Note" : quickNote.title
                modeLabel = "Note"
                iconName = "note.text"
                previewSnippet = String(quickNote.body.prefix(80))
                singlePayload = ReceiptTemplateEngine.buildQuickNoteESCPOS(
                    title: quickNote.title,
                    body: quickNote.body,
                    includeTimestamp: quickNote.includeTimestamp,
                    settings: currentSettings
                )

            case .photo:
                #if canImport(UIKit)
                let paperWidth = currentSettings.paperWidth
                let algorithm = photoModel.ditheringAlgorithm
                let adjustments = effectiveImageAdjustments(photoModel.adjustments)

                if photoModel.isPhotoboothMode {
                    guard !photoModel.photoboothImages.isEmpty else {
                        lastErrorMessage = L10n.pick(
                            en: "Add 1 to 4 photos to build a photobooth strip before printing.",
                            de: "Füge vor dem Drucken 1 bis 4 Fotos für den Fotostreifen hinzu.",
                            ru: "Добавьте от 1 до 4 фото для фотоленты перед печатью.",
                            language: currentSettings.appLanguage
                        )
                        HapticEngine.warning()
                        return
                    }
                    let stripImages = Array(photoModel.photoboothImages.prefix(4))
                    let stripTitle = photoModel.caption
                    let showSprockets = photoModel.showSprockets
                    let dateFormatter = DateFormatter()
                    dateFormatter.locale = Locale(identifier: currentSettings.appLanguage.localeIdentifier)
                    dateFormatter.dateStyle = .medium
                    dateFormatter.timeStyle = .none
                    let dateText = dateFormatter.string(from: Date())
                    jobName = stripTitle.isEmpty
                        ? L10n.pick(en: "Photobooth Strip", de: "Fotostreifen", ru: "Фотолента", language: currentSettings.appLanguage)
                        : stripTitle
                    modeLabel = L10n.pick(en: "Photobooth", de: "Fotokabine", ru: "Фотобудка", language: currentSettings.appLanguage)
                    iconName = "film"
                    previewSnippet = "\(stripImages.count) • \(algorithm.displayName(for: currentSettings.appLanguage))"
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
                            language: currentSettings.appLanguage
                        )
                        HapticEngine.error()
                        return
                    }
                    singlePayload = ReceiptTemplateEngine.buildPhotoboothESCPOS(
                        bitmap: stripBitmap,
                        settings: currentSettings
                    )
                } else {
                    guard let sourceImage = photoModel.sourceImage else {
                        lastErrorMessage = L10n.pick(
                            en: "Choose a photo or load the sample graphic before printing.",
                            de: "Wähle vor dem Drucken ein Foto oder die Beispielgrafik aus.",
                            ru: "Выберите фото или загрузите образец перед печатью.",
                            language: currentSettings.appLanguage
                        )
                        HapticEngine.warning()
                        return
                    }
                    jobName = photoModel.caption.isEmpty
                        ? L10n.pick(en: "Photo Print", de: "Fotodruck", ru: "Печать фото", language: currentSettings.appLanguage)
                        : photoModel.caption
                    modeLabel = L10n.t(.modePhoto, currentSettings.appLanguage)
                    iconName = "photo"
                    previewSnippet = photoModel.caption.isEmpty ? algorithm.displayName(for: currentSettings.appLanguage) : photoModel.caption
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
                            language: currentSettings.appLanguage
                        )
                        HapticEngine.error()
                        return
                    }
                    singlePayload = ReceiptTemplateEngine.buildPhotoESCPOS(
                        bitmap: bitmap,
                        caption: photoModel.caption,
                        showBorderFrame: photoModel.showBorderFrame,
                        settings: currentSettings
                    )
                }
                #else
                lastErrorMessage = "Photo rasterization requires UIKit."
                return
                #endif

            case .qrLabel:
                jobName = qrLabelModel.headline.isEmpty ? "QR & Label" : qrLabelModel.headline
                modeLabel = "QR/Label"
                iconName = "qrcode"
                previewSnippet = qrLabelModel.resolvedQRPayload ?? qrLabelModel.resolvedBarcodePayload ?? qrLabelModel.subtitle
                singlePayload = try ReceiptTemplateEngine.buildQRLabelESCPOS(
                    headline: qrLabelModel.headline,
                    subtitle: qrLabelModel.subtitle,
                    qrPayload: qrLabelModel.resolvedQRPayload,
                    barcodePayload: qrLabelModel.resolvedBarcodePayload,
                    barcodeSymbology: qrLabelModel.barcodeSymbology,
                    footer: qrLabelModel.footer,
                    settings: currentSettings
                )

            case .templates:
                jobName = templateDocument.title.isEmpty ? templateDocument.kind.title : templateDocument.title
                modeLabel = templateDocument.kind.title
                iconName = templateDocument.kind.icon
                previewSnippet = templateDocument.subtitle.isEmpty ? templateDocument.kind.subtitle : templateDocument.subtitle
                singlePayload = ReceiptTemplateEngine.buildESCPOS(
                    document: templateDocument,
                    settings: currentSettings
                )

            case .creative:
                switch selectedCreativeTool {
                case .draw:
                    guard let bitmap = drawingModel.renderedBitmap else {
                        lastErrorMessage = L10n.pick(
                            en: "Draw a doodle or add a stamp before printing.",
                            de: "Zeichne eine Skizze oder füge vor dem Drucken einen Stempel hinzu.",
                            ru: "Нарисуйте эскиз или добавьте штамп перед печатью.",
                            language: currentSettings.appLanguage
                        )
                        HapticEngine.warning()
                        return
                    }
                    jobName = drawingModel.title.isEmpty
                        ? L10n.pick(en: "Quick Doodle", de: "Kurze Skizze", ru: "Быстрый рисунок", language: currentSettings.appLanguage)
                        : drawingModel.title
                    modeLabel = L10n.t(.toolDraw, currentSettings.appLanguage)
                    iconName = "scribble.variable"
                    previewSnippet = "\(bitmap.width)×\(bitmap.height) px"
                    singlePayload = ReceiptTemplateEngine.buildDrawingESCPOS(
                        bitmap: bitmap,
                        title: drawingModel.title,
                        settings: currentSettings
                    )

                case .banner:
                    jobName = bannerDocument.text.isEmpty
                        ? L10n.pick(en: "Thermal Banner", de: "Thermo-Banner", ru: "Термобаннер", language: currentSettings.appLanguage)
                        : bannerDocument.text
                    modeLabel = L10n.t(.toolBanner, currentSettings.appLanguage)
                    iconName = "textformat.size"
                    previewSnippet = "\(bannerDocument.orientation.displayName(for: currentSettings.appLanguage)) • \(bannerDocument.decoration.displayName(for: currentSettings.appLanguage))"
                    let doc = bannerDocument
                    singlePayload = await Task.detached(priority: .userInitiated) {
                        ThermalBannerEngine.buildESCPOS(document: doc, settings: currentSettings)
                    }.value

                case .puzzle:
                    let puzzle = puzzleModel.currentPuzzle
                    jobName = puzzle.title
                    modeLabel = "Puzzle"
                    iconName = puzzle.kind.systemImage
                    previewSnippet = "\(puzzle.subtitle) • Seed #\(puzzle.seed)"
                    singlePayload = ThermalPuzzleEngine.buildESCPOS(
                        puzzle: puzzle,
                        includeSolution: puzzleModel.includeSolution,
                        settings: currentSettings
                    )

                case .calendarFun:
                    switch calendarFunModel.kind {
                    case .monthCalendar:
                        jobName = calendarFunModel.calendarTitle.isEmpty ? "Month Calendar" : calendarFunModel.calendarTitle
                        modeLabel = "Calendar"
                        iconName = "calendar"
                        previewSnippet = "\(calendarFunModel.year)-\(String(format: "%02d", calendarFunModel.month))"
                        singlePayload = ThermalCalendarEngine.buildMonthCalendarESCPOS(
                            year: calendarFunModel.year,
                            month: calendarFunModel.month,
                            highlightDay: nil,
                            title: calendarFunModel.calendarTitle,
                            notesPrompt: calendarFunModel.includeNotesLines,
                            settings: currentSettings
                        )
                    case .weeklyPlanner:
                        jobName = calendarFunModel.weekTitle.isEmpty ? "Weekly Planner" : calendarFunModel.weekTitle
                        modeLabel = "Planner"
                        iconName = "checklist"
                        previewSnippet = "Mon–Sun checklist"
                        singlePayload = ThermalCalendarEngine.buildWeeklyPlannerESCPOS(
                            weekTitle: calendarFunModel.weekTitle,
                            settings: currentSettings
                        )
                    case .billSplitter:
                        let input = calendarFunModel.billSplit
                        let breakdown = ThermalCalendarEngine.computeBillSplit(input)
                        jobName = input.title.isEmpty ? "Bill Split" : input.title
                        modeLabel = "Bill Split"
                        iconName = "divide.circle"
                        previewSnippet = String(format: "$%.2f each (%d people)", breakdown.perPerson, max(1, input.peopleCount))
                        singlePayload = ThermalCalendarEngine.buildBillSplitESCPOS(
                            input: input,
                            settings: currentSettings
                        )
                    case .fortuneSlip:
                        let fortune = calendarFunModel.currentFortune
                        jobName = "Fortune Slip"
                        modeLabel = "Fortune"
                        iconName = "sparkles"
                        previewSnippet = String(fortune.quote.prefix(80))
                        singlePayload = ThermalCalendarEngine.buildFortuneESCPOS(
                            fortune: fortune,
                            settings: currentSettings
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
                                language: currentSettings.appLanguage
                            )
                            HapticEngine.warning()
                            return
                        }
                        let cap = max(1, min(importedFileModel.pdfPageCount, 20))
                        let lower = max(1, min(importedFileModel.startPage, cap))
                        let upper = max(lower, min(importedFileModel.endPage, cap))
                        let paperWidth = currentSettings.paperWidth
                        let dithering = importedFileModel.dithering
                        let pdfAdjustments = effectiveImageAdjustments(.init())
                        jobName = importedFileModel.fileName.isEmpty
                            ? L10n.pick(en: "Imported PDF", de: "Importiertes PDF", ru: "Импортированный PDF", language: currentSettings.appLanguage)
                            : importedFileModel.fileName
                        modeLabel = "PDF"
                        iconName = "doc.richtext"
                        previewSnippet = lower == upper
                            ? L10n.pick(en: "Page \(lower)", de: "Seite \(lower)", ru: "Стр. \(lower)", language: currentSettings.appLanguage)
                            : L10n.pick(en: "Pages \(lower)–\(upper)", de: "Seiten \(lower)–\(upper)", ru: "Стр. \(lower)–\(upper)", language: currentSettings.appLanguage)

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
                                language: currentSettings.appLanguage
                            )
                            HapticEngine.error()
                            return
                        }
                        singlePayload = ESCPOSBuilder.build(paperWidth: currentSettings.paperWidth) { builder in
                            builder.initialize()
                            builder.codePage(currentSettings.codePage)
                            for (index, bitmap) in bitmaps.enumerated() {
                                builder.rasterImage(bitmap, mode: .normal, maxBandHeight: 256)
                                if index < bitmaps.count - 1 {
                                    builder.feed(lines: 2)
                                }
                            }
                            builder.feed(lines: currentSettings.extraFeedLinesBeforeCut)
                            if currentSettings.autoCut {
                                builder.cut(mode: currentSettings.cutMode, feedMotionUnits: 0)
                            }
                        }
                        #else
                        lastErrorMessage = "PDF rasterization requires UIKit."
                        return
                        #endif

                    case .text:
                        jobName = importedFileModel.fileName.isEmpty ? "Imported Text" : importedFileModel.fileName
                        modeLabel = "Text File"
                        iconName = "doc.text"
                        previewSnippet = String(importedFileModel.textContent.prefix(80))
                        singlePayload = ReceiptTemplateEngine.buildQuickNoteESCPOS(
                            title: importedFileModel.includeHeader ? importedFileModel.fileName : "",
                            body: importedFileModel.textContent,
                            includeTimestamp: importedFileModel.includeTimestamp,
                            settings: currentSettings
                        )

                    case nil:
                        lastErrorMessage = L10n.pick(
                            en: "Choose a PDF or text file before printing.",
                            de: "Wähle vor dem Drucken eine PDF- oder Textdatei aus.",
                            ru: "Выберите PDF или текстовый файл перед печатью.",
                            language: currentSettings.appLanguage
                        )
                        HapticEngine.warning()
                        return
                    }
                }
            }

            let finalPayload: Data
            if copies > 1 {
                finalPayload = ESCPOSBuilder.buildCopies(copies: copies, paperWidth: currentSettings.paperWidth) { builder in
                    builder.raw(singlePayload)
                }
            } else {
                finalPayload = singlePayload
            }
            let displayName = copies > 1 ? "\(jobName) (\(copies)×)" : jobName

            await executePrintJob(
                name: displayName,
                data: finalPayload,
                modeLabel: modeLabel,
                iconName: iconName,
                previewSnippet: previewSnippet,
                recordInHistory: true
            )
        } catch {
            lastErrorMessage = error.localizedDescription
            HapticEngine.error()
        }
    }

    public func feedAndCut() async {
        guard !isPrinting else { return }
        lastErrorMessage = nil
        if !(await ensureConnectedForPrinting()) {
            return
        }

        let currentSettings = settings
        let data = ESCPOSBuilder.build(paperWidth: currentSettings.paperWidth) { builder in
            builder.initialize()
            builder.feed(lines: max(currentSettings.extraFeedLinesBeforeCut, 3))
            builder.cut(mode: currentSettings.cutMode, feedMotionUnits: 0)
        }
        await executePrintJob(name: "Feed & Cut", data: data)
    }

    public func printTestPage() async {
        guard !isPrinting else { return }
        lastErrorMessage = nil
        if !(await ensureConnectedForPrinting()) {
            return
        }

        let endpoint = activeEndpoint ?? .simulatorMock
        let summary: String
        switch endpoint.transportType {
        case .lanTCP:
            summary = "LAN \(endpoint.host ?? "Unknown"):\(endpoint.port ?? 9100)"
        case .bluetoothMFi:
            summary = "Bluetooth MFi (com.epson.escpos)"
        case .simulatorMock:
            summary = "Simulator Mock Printer"
        }

        let data = ReceiptTemplateEngine.buildTestPageESCPOS(
            printerName: endpoint.name,
            endpointSummary: summary,
            settings: settings
        )
        await executePrintJob(
            name: "TM-m30 Test Page",
            data: data,
            modeLabel: "Test Page",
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
        await executePrintJob(name: "Cash Drawer Kick", data: data)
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
        guard url.scheme?.lowercased() == "glassprint" else { return }
        let host = url.host?.lowercased() ?? ""
        let path = url.path.lowercased()

        if host == "share" || path == "/share" {
            Task { @MainActor [weak self] in
                await self?.consumePendingSharedPayloadIfNeeded()
            }
            return
        }

        if host == "setup" || path == "/setup" {
            openSetupFlow()
            return
        }

        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let items = components.queryItems {
            if host == "note", let text = items.first(where: { $0.name == "text" })?.value {
                quickNote.body = text
                selectedMode = .note
                showToast(L10n.pick(
                    en: "Loaded shared note",
                    de: "Geteilte Notiz geladen",
                    ru: "Заметка загружена",
                    language: settings.appLanguage
                ))
            } else if host == "qr", let data = items.first(where: { $0.name == "data" })?.value {
                qrLabelModel.kind = .text
                qrLabelModel.textOrURL = data
                selectedMode = .qrLabel
                showToast(L10n.pick(
                    en: "Loaded QR label",
                    de: "QR-Etikett geladen",
                    ru: "QR-метка загружена",
                    language: settings.appLanguage
                ))
            }
        }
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
