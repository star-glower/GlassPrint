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
        self.connectionManager = PrinterConnectionManager(settings: loadedSettings)
        self.discoveryService = PrinterDiscoveryService(userDefaultsSuiteName: SharedAppGroupStore.appGroupID)
        self.diagnosticsService = PrinterDiagnosticsService()

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.autoDetectAndConnectIfAvailable()
        }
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

            showToast("Connected to \(endpoint.name)")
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
        showToast("Printer disconnected")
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
            let jobName: String
            let payload: Data

            switch selectedMode {
            case .note:
                jobName = quickNote.title.isEmpty ? "Quick Note" : quickNote.title
                payload = ReceiptTemplateEngine.buildQuickNoteESCPOS(
                    title: quickNote.title,
                    body: quickNote.body,
                    includeTimestamp: quickNote.includeTimestamp,
                    settings: settings
                )

            case .photo:
                #if canImport(UIKit)
                guard let sourceImage = photoModel.sourceImage else {
                    lastErrorMessage = "Choose a photo or load the sample graphic before printing."
                    HapticEngine.warning()
                    return
                }
                jobName = photoModel.caption.isEmpty ? "Photo Print" : photoModel.caption
                let paperWidth = settings.paperWidth
                let algorithm = photoModel.ditheringAlgorithm
                let adjustments = photoModel.adjustments
                let bitmap = await Task.detached(priority: .userInitiated) {
                    UIImageRasterBridge.makeDitheredBitmap(
                        from: sourceImage,
                        paperWidth: paperWidth,
                        algorithm: algorithm,
                        options: adjustments
                    )
                }.value
                guard let bitmap else {
                    lastErrorMessage = "Unable to rasterize the selected image."
                    HapticEngine.error()
                    return
                }
                payload = ReceiptTemplateEngine.buildPhotoESCPOS(
                    bitmap: bitmap,
                    caption: photoModel.caption,
                    showBorderFrame: photoModel.showBorderFrame,
                    settings: settings
                )
                #else
                lastErrorMessage = "Photo rasterization requires UIKit."
                return
                #endif

            case .qrLabel:
                jobName = qrLabelModel.headline.isEmpty ? "QR & Label" : qrLabelModel.headline
                payload = try ReceiptTemplateEngine.buildQRLabelESCPOS(
                    headline: qrLabelModel.headline,
                    subtitle: qrLabelModel.subtitle,
                    qrPayload: qrLabelModel.resolvedQRPayload,
                    barcodePayload: qrLabelModel.resolvedBarcodePayload,
                    barcodeSymbology: qrLabelModel.barcodeSymbology,
                    footer: qrLabelModel.footer,
                    settings: settings
                )

            case .templates:
                jobName = templateDocument.title.isEmpty ? templateDocument.kind.title : templateDocument.title
                payload = ReceiptTemplateEngine.buildESCPOS(
                    document: templateDocument,
                    settings: settings
                )
            }

            await executePrintJob(name: jobName, data: payload)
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
        await executePrintJob(name: "TM-m30 Test Page", data: data)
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
        lastErrorMessage = "No printer connected. Open Printers to pair or enable Simulator Mock."
        showPrintersSheet = true
        HapticEngine.warning()
        return false
    }

    private func executePrintJob(name: String, data: Data) async {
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
            showToast("Printed \"\(name)\"")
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
            showToast("No TCP 9100 printers responded on this Wi-Fi")
        } else {
            showToast("Found \(found.count) LAN printer\(found.count == 1 ? "" : "s")")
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
                showToast("Loaded shared note")
            } else if host == "qr", let data = items.first(where: { $0.name == "data" })?.value {
                qrLabelModel.kind = .text
                qrLabelModel.textOrURL = data
                selectedMode = .qrLabel
                showToast("Loaded QR label")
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
            quickNote.title = payload.title.isEmpty ? "Shared Note" : payload.title
            quickNote.body = payload.textContent ?? ""
            showToast("Loaded shared note")

        case .url:
            selectedMode = .qrLabel
            qrLabelModel.kind = .url
            qrLabelModel.headline = payload.title.isEmpty ? "Shared Link" : payload.title
            qrLabelModel.textOrURL = payload.textContent ?? ""
            showToast("Loaded shared URL as QR label")

        case .imageData:
            #if canImport(UIKit)
            guard let data = payload.binaryData, let image = UIImage(data: data) else {
                lastErrorMessage = "The shared image could not be decoded."
                HapticEngine.error()
                return
            }
            selectedMode = .photo
            photoModel.sourceImage = image
            photoModel.caption = payload.title
            let paperWidth = settings.paperWidth
            let algorithm = photoModel.ditheringAlgorithm
            let adjustments = photoModel.adjustments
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
            showToast("Loaded shared photo")
            #else
            lastErrorMessage = "Shared images require UIKit."
            #endif

        case .pdfData:
            #if canImport(UIKit)
            guard let data = payload.binaryData else {
                lastErrorMessage = "The shared PDF contained no data."
                HapticEngine.error()
                return
            }
            let paperWidth = settings.paperWidth
            let algorithm = settings.defaultDithering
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
                let bitmap = DitheringEngine.dither(firstPage, algorithm: algorithm)
                let preview = UIImageRasterBridge.makePreviewImage(from: bitmap)
                return (preview, totalCount)
            }.value

            guard let previewImage = rendered.0 else {
                lastErrorMessage = "The shared PDF could not be rasterized."
                HapticEngine.error()
                return
            }
            selectedMode = .photo
            photoModel.sourceImage = previewImage
            photoModel.previewImage = previewImage
            photoModel.ditheringAlgorithm = .threshold
            photoModel.caption = payload.title
            if rendered.1 > 1 {
                showToast("Loaded PDF page 1 of \(rendered.1)")
            } else {
                showToast("Loaded shared PDF")
            }
            #else
            lastErrorMessage = "Shared PDFs require UIKit."
            #endif
        }

        HapticEngine.success()
    }

    // MARK: - Helpers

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
