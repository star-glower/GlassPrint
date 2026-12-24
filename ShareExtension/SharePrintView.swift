#if canImport(UIKit)
import SwiftUI
import UIKit
import PDFKit
import Observation
#if canImport(ExternalAccessory)
import ExternalAccessory
#endif

@MainActor
@Observable
private final class SharePrintProgressState {
    var fraction: Double = 0.0
}

private enum PDFPageRangeMode: String, CaseIterable, Identifiable {
    case all
    case first
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All Pages"
        case .first: return "First Page"
        case .custom: return "Custom"
        }
    }
}

/// Adaptive Liquid Glass sheet shared by the Share Extension and Share Sheet Action Extension.
/// Auto-detects already-connected Epson TM-m30 printers and provides rich PDF and text print controls.
public struct SharePrintView: View {
    public let payload: SharedAppGroupStore.SharedPrintPayload?
    public let isLoading: Bool
    public let headerSubtitle: String
    public let onOpenInStudio: @MainActor (SharedAppGroupStore.SharedPrintPayload) -> Void
    public let onOpenSetup: (@MainActor () -> Void)?
    public let onDismiss: @MainActor () -> Void

    @State private var settings: PrinterSettings
    @State private var targetEndpoint: PrinterEndpoint
    @State private var availableEndpoints: [PrinterEndpoint]
    @State private var connectedBluetoothIDs: Set<String>

    @State private var isPrinting: Bool = false
    @State private var progressState = SharePrintProgressState()
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var didPrintSuccessfully: Bool = false

    // Image / PDF preview state
    @State private var previewImage: UIImage?
    @State private var isRenderingPreview: Bool = false
    @State private var pdfPageCount: Int = 1
    @State private var pdfRangeMode: PDFPageRangeMode = .all
    @State private var startPage: Int = 1
    @State private var endPage: Int = 1
    @State private var pdfDithering: DitheringAlgorithm = .threshold

    // Text file print options
    @State private var includeFilenameHeader: Bool = true
    @State private var includeTimestamp: Bool = true

    private static let maxPrintablePDFPages = 20

    public init(
        payload: SharedAppGroupStore.SharedPrintPayload?,
        isLoading: Bool,
        headerSubtitle: String = "Quick Print Share Sheet",
        onOpenInStudio: @escaping @MainActor (SharedAppGroupStore.SharedPrintPayload) -> Void,
        onOpenSetup: (@MainActor () -> Void)? = nil,
        onDismiss: @escaping @MainActor () -> Void
    ) {
        self.payload = payload
        self.isLoading = isLoading
        self.headerSubtitle = headerSubtitle
        self.onOpenInStudio = onOpenInStudio
        self.onOpenSetup = onOpenSetup
        self.onDismiss = onDismiss

        let loadedSettings = SharedAppGroupStore.loadSettings()
        let detected = Self.detectAvailablePrinters()
        _settings = State(initialValue: loadedSettings)
        _targetEndpoint = State(initialValue: detected.preferred)
        _availableEndpoints = State(initialValue: detected.options)
        _connectedBluetoothIDs = State(initialValue: detected.connectedIDs)
    }

    public var body: some View {
        AdaptiveGlassContainer(spacing: 14) {
            ScrollView {
                VStack(spacing: 14) {
                    headerBar

                    if isLoading {
                        loadingCard
                    } else if let payload {
                        printerTargetCard
                        previewCard(for: payload)
                        if payload.kind == .pdfData {
                            pdfControlsCard
                        } else if payload.kind == .text {
                            textControlsCard
                        } else {
                            paperWidthCompactCard
                        }
                        feedbackBanner
                        actionButtons(for: payload)
                    } else {
                        emptyCard
                    }
                }
                .padding(18)
            }
            .background(backdropGradient.ignoresSafeArea())
        }
        .task {
            refreshDetectedPrinters()
        }
        .task(id: previewTaskID) {
            await preparePreviewIfNeeded()
        }
    }

    private var previewTaskID: String {
        let id = payload?.id.uuidString ?? "none"
        return "\(id)|\(settings.paperWidth.rawValue)|\(pdfDithering.rawValue)|\(pdfRangeMode.rawValue)|\(startPage)"
    }

    private var backdropGradient: some View {
        LinearGradient(
            colors: [
                Color(uiColor: .systemGroupedBackground),
                Color(uiColor: .secondarySystemGroupedBackground)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var headerBar: some View {
        HStack {
            HStack(spacing: 10) {
                Image(systemName: "printer.fill")
                    .font(.headline)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 1) {
                    Text("GlassPrint")
                        .font(.headline)
                    Text(headerSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let onOpenSetup {
                Button {
                    HapticEngine.impactLight()
                    onOpenSetup()
                } label: {
                    Label("Setup", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                }
                .adaptiveGlassButton(prominent: false)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 30, height: 30)
            }
            .adaptiveGlassButton(prominent: false)
            .accessibilityLabel("Close")
        }
    }

    private var loadingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text("Preparing shared item…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
        .padding()
        .adaptiveGlassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var emptyCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.questionmark")
                .font(.system(size: 38))
                .foregroundStyle(.secondary)
            Text("Unsupported Item")
                .font(.headline)
            Text("Share a PDF, text file (.txt, .md, .rtf), photo, or link to print on your Epson TM-m30.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(action: onDismiss) {
                Text("Done")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 10)
                    .background(Color.blue, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .adaptiveGlassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: - Printer Auto-Detection Card

    private var printerTargetCard: some View {
        let isLiveConnected = connectedBluetoothIDs.contains(targetEndpoint.id)
        let dotColor: Color = {
            if isLiveConnected { return .green }
            if targetEndpoint.transportType == .simulatorMock { return .orange }
            return .blue
        }()

        return HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: targetEndpoint.transportType.systemImageName)
                    .font(.title3)
                    .foregroundStyle(dotColor)
                    .frame(width: 36, height: 36)
                    .background(dotColor.opacity(0.12), in: Circle())
                Circle()
                    .fill(dotColor)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().stroke(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 1.5))
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(targetEndpoint.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if isLiveConnected {
                        Text("Connected")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.14), in: Capsule())
                    }
                }
                Text(targetDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Menu {
                ForEach(availableEndpoints) { endpoint in
                    Button {
                        targetEndpoint = endpoint
                        didPrintSuccessfully = false
                        statusMessage = nil
                        errorMessage = nil
                        HapticEngine.impactLight()
                    } label: {
                        HStack {
                            Text(menuLabel(for: endpoint))
                            if endpoint.id == targetEndpoint.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                if let onOpenSetup {
                    Divider()
                    Button {
                        onOpenSetup()
                    } label: {
                        Label("Run Printer Setup", systemImage: "slider.horizontal.3")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("Switch")
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.blue)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.blue.opacity(0.12), in: Capsule())
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Preview Card

    private func previewCard(for payload: SharedAppGroupStore.SharedPrintPayload) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: iconName(for: payload.kind))
                    .foregroundStyle(.blue)
                Text(payload.title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text(badgeText(for: payload.kind))
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.14), in: Capsule())
                    .foregroundStyle(.blue)
            }

            Divider()

            switch payload.kind {
            case .text:
                textPreviewSection(for: payload)

            case .url:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Will print as a scannable QR code card")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(payload.textContent ?? "")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.blue)
                        .lineLimit(4)
                }

            case .imageData, .pdfData:
                VStack(spacing: 8) {
                    if let previewImage {
                        Image(uiImage: previewImage)
                            .resizable()
                            .interpolation(payload.kind == .pdfData ? .none : .high)
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.black.opacity(0.08), lineWidth: 1)
                            )
                    } else if isRenderingPreview {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Rendering thermal preview…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 140)
                    } else {
                        Text("Preview unavailable")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    }

                    if payload.kind == .pdfData {
                        HStack {
                            Text("Previewing page \(previewPageNumber) of \(pdfPageCount)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            if isRenderingPreview {
                                ProgressView()
                                    .controlSize(.mini)
                            }
                            Text("\(settings.paperWidth.dotWidth) dots wide")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func textPreviewSection(for payload: SharedAppGroupStore.SharedPrintPayload) -> some View {
        let content = payload.textContent ?? ""
        let stats = textStatistics(for: content)
        let columns = settings.paperWidth.charactersPerLineFontA
        let wrappedLines = wrappedPreviewLines(title: payload.title, body: content, columns: columns)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(stats.lines) line\(stats.lines == 1 ? "" : "s") • \(stats.characters) chars")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(columns) cols (\(settings.paperWidth.millimeterWidth)mm)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView(.vertical, showsIndicators: true) {
                Text(wrappedLines.joined(separator: "\n"))
                    .font(.system(size: settings.paperWidth == .mm80 ? 10.5 : 11, design: .monospaced))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(maxWidth: .infinity, minHeight: 120, maxHeight: 220)
            .background(Color(red: 0.99, green: 0.985, blue: 0.965), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.black.opacity(0.08), lineWidth: 1)
            )
        }
    }

    // MARK: - Format-Specific Controls

    private var pdfControlsCard: some View {
        let maxSelectablePage = max(1, min(pdfPageCount, Self.maxPrintablePDFPages))

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("PDF Print Options")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(pdfPageCount) page\(pdfPageCount == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            paperWidthPicker

            Picker("Page Range", selection: $pdfRangeMode) {
                ForEach(PDFPageRangeMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: pdfRangeMode) { _, mode in
                switch mode {
                case .all:
                    startPage = 1
                    endPage = maxSelectablePage
                case .first:
                    startPage = 1
                    endPage = 1
                case .custom:
                    startPage = min(max(1, startPage), maxSelectablePage)
                    endPage = min(max(startPage, endPage), maxSelectablePage)
                }
            }

            if pdfRangeMode == .custom {
                VStack(spacing: 8) {
                    Stepper(
                        "From Page \(startPage)",
                        value: $startPage,
                        in: 1...maxSelectablePage
                    )
                    .font(.subheadline)
                    .onChange(of: startPage) { _, newValue in
                        if endPage < newValue {
                            endPage = newValue
                        }
                    }

                    Stepper(
                        "To Page \(endPage)",
                        value: $endPage,
                        in: startPage...maxSelectablePage
                    )
                    .font(.subheadline)
                }
            } else if pdfRangeMode == .all && pdfPageCount > Self.maxPrintablePDFPages {
                Text("Direct printing is capped at the first \(Self.maxPrintablePDFPages) pages to protect the printer buffer.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Dithering")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Picker("Dithering", selection: $pdfDithering) {
                    ForEach([DitheringAlgorithm.threshold, .atkinson, .floydSteinberg]) { algo in
                        Text(algo.displayName).tag(algo)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var textControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Text File Options")
                .font(.subheadline.weight(.semibold))

            paperWidthPicker

            Toggle("Print Filename Header", isOn: $includeFilenameHeader)
                .font(.subheadline)

            Toggle("Include Timestamp", isOn: $includeTimestamp)
                .font(.subheadline)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var paperWidthCompactCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paper Width")
                .font(.subheadline.weight(.semibold))
            paperWidthPicker
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var paperWidthPicker: some View {
        Picker("Paper Width", selection: $settings.paperWidth) {
            ForEach(PaperWidth.allCases) { width in
                Text("\(width.millimeterWidth)mm").tag(width)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Status & Actions

    @ViewBuilder
    private var feedbackBanner: some View {
        if isPrinting {
            VStack(spacing: 6) {
                ProgressView(value: progressState.fraction)
                    .tint(.blue)
                Text("Sending ESC/POS… \(Int(progressState.fraction * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        } else if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else if let statusMessage {
            Label(statusMessage, systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.medium))
                .foregroundStyle(.green)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func actionButtons(for payload: SharedAppGroupStore.SharedPrintPayload) -> some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    await printImmediately(payload)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: didPrintSuccessfully ? "checkmark" : "printer.fill")
                    Text(primaryButtonTitle(for: payload))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .adaptiveGlassButton(prominent: true, tint: didPrintSuccessfully ? .green : .blue)
            .disabled(isPrinting)

            Button {
                HapticEngine.impactLight()
                onOpenInStudio(payload)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.forward.app")
                    Text("Open in GlassPrint Studio")
                        .fontWeight(.medium)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .adaptiveGlassButton(prominent: false)
            .disabled(isPrinting)
        }
    }

    private func primaryButtonTitle(for payload: SharedAppGroupStore.SharedPrintPayload) -> String {
        if didPrintSuccessfully {
            return "Printed — Tap to Print Again"
        }
        switch payload.kind {
        case .pdfData:
            let range = effectivePDFPageRange
            if range.count == 1 {
                return "Print PDF (Page \(range.lowerBound))"
            }
            return "Print PDF (Pages \(range.lowerBound)–\(range.upperBound))"
        case .text:
            return "Print Text File"
        case .imageData:
            return "Print Photo"
        case .url:
            return "Print QR Label"
        }
    }

    // MARK: - Helpers

    private var previewPageNumber: Int {
        switch pdfRangeMode {
        case .first:
            return 1
        case .all, .custom:
            return max(1, min(startPage, max(1, pdfPageCount)))
        }
    }

    private var effectivePDFPageRange: ClosedRange<Int> {
        let cap = max(1, min(pdfPageCount, Self.maxPrintablePDFPages))
        switch pdfRangeMode {
        case .all:
            return 1...cap
        case .first:
            return 1...1
        case .custom:
            let lower = max(1, min(startPage, cap))
            let upper = max(lower, min(endPage, cap))
            return lower...upper
        }
    }

    private var targetDescription: String {
        switch targetEndpoint.transportType {
        case .lanTCP:
            return "LAN \(targetEndpoint.host ?? ""):\(targetEndpoint.port ?? 9100) • \(settings.paperWidth.displayName)"
        case .bluetoothMFi:
            return "Bluetooth MFi • \(settings.paperWidth.displayName)"
        case .simulatorMock:
            return "Simulator Mock • \(settings.paperWidth.displayName)"
        }
    }

    private func menuLabel(for endpoint: PrinterEndpoint) -> String {
        if connectedBluetoothIDs.contains(endpoint.id) {
            return "\(endpoint.name) (Connected)"
        }
        switch endpoint.transportType {
        case .lanTCP:
            return "\(endpoint.name) (\(endpoint.host ?? "LAN"))"
        case .bluetoothMFi:
            return "\(endpoint.name) (Bluetooth)"
        case .simulatorMock:
            return "Simulator Mock Printer"
        }
    }

    private func iconName(for kind: SharedAppGroupStore.PayloadKind) -> String {
        switch kind {
        case .text: return "doc.text"
        case .url: return "qrcode"
        case .imageData: return "photo"
        case .pdfData: return "doc.richtext"
        }
    }

    private func badgeText(for kind: SharedAppGroupStore.PayloadKind) -> String {
        switch kind {
        case .text: return "TEXT"
        case .url: return "QR LINK"
        case .imageData: return "PHOTO"
        case .pdfData: return "PDF"
        }
    }

    private func textStatistics(for text: String) -> (lines: Int, characters: Int) {
        let lines = text.isEmpty ? 0 : text.components(separatedBy: .newlines).count
        return (lines, text.count)
    }

    private func wrappedPreviewLines(title: String, body: String, columns: Int) -> [String] {
        var output: [String] = []
        if includeFilenameHeader && !title.isEmpty {
            output.append(contentsOf: TextLayoutEngine.wrap(title, maxColumns: columns))
            output.append(TextLayoutEngine.horizontalRule(columns: columns, character: "-"))
        }
        let bodyLines = TextLayoutEngine.wrap(body, maxColumns: columns)
        output.append(contentsOf: bodyLines.prefix(120))
        if bodyLines.count > 120 {
            output.append("… (\(bodyLines.count - 120) more lines)")
        }
        if includeTimestamp {
            output.append("")
            output.append(Date().formatted(date: .abbreviated, time: .shortened))
        }
        return output
    }

    private func refreshDetectedPrinters() {
        let detected = Self.detectAvailablePrinters()
        availableEndpoints = detected.options
        connectedBluetoothIDs = detected.connectedIDs
        if !availableEndpoints.contains(where: { $0.id == targetEndpoint.id })
            || (targetEndpoint.transportType == .simulatorMock && detected.preferred.transportType != .simulatorMock) {
            targetEndpoint = detected.preferred
        }
    }

    private static func detectAvailablePrinters() -> (
        preferred: PrinterEndpoint,
        options: [PrinterEndpoint],
        connectedIDs: Set<String>
    ) {
        var bluetoothPrinters: [PrinterEndpoint] = []
        #if canImport(ExternalAccessory)
        bluetoothPrinters = ExternalAccessoryTransport.connectedEpsonAccessories()
        #endif
        let connectedIDs = Set(bluetoothPrinters.map(\.id))

        let lastPrinter = SharedAppGroupStore.loadLastPrinter()
        let favorites = SharedAppGroupStore.loadSavedFavorites()

        var options: [PrinterEndpoint] = []
        var seenIDs: Set<String> = []
        func appendUnique(_ endpoint: PrinterEndpoint) {
            if seenIDs.insert(endpoint.id).inserted {
                options.append(endpoint)
            }
        }

        for printer in bluetoothPrinters {
            appendUnique(printer)
        }
        if let lastPrinter {
            appendUnique(lastPrinter)
        }
        for favorite in favorites {
            appendUnique(favorite)
        }
        appendUnique(.simulatorMock)

        let preferred = bluetoothPrinters.first
            ?? lastPrinter
            ?? favorites.first
            ?? .simulatorMock

        return (preferred, options, connectedIDs)
    }

    private func preparePreviewIfNeeded() async {
        guard let payload else { return }
        switch payload.kind {
        case .imageData:
            if let data = payload.binaryData {
                previewImage = UIImage(data: data)
            }

        case .pdfData:
            guard let data = payload.binaryData else { return }
            isRenderingPreview = true
            let paperWidth = settings.paperWidth
            let dithering = pdfDithering
            let desiredPage = previewPageNumber

            let rendered = await Task.detached(priority: .userInitiated) { () -> (UIImage?, Int) in
                guard let document = PDFDocument(data: data) else {
                    return (nil, 1)
                }
                let totalPages = max(1, document.pageCount)
                let clampedPage = max(1, min(desiredPage, totalPages))
                guard let grayscale = Self.renderSinglePDFPage(
                    document: document,
                    pageIndex: clampedPage - 1,
                    paperWidth: paperWidth
                ) else {
                    return (nil, totalPages)
                }
                let bitmap = DitheringEngine.dither(grayscale, algorithm: dithering)
                return (UIImageRasterBridge.makePreviewImage(from: bitmap), totalPages)
            }.value

            guard !Task.isCancelled else { return }
            pdfPageCount = rendered.1
            let cap = max(1, min(rendered.1, Self.maxPrintablePDFPages))
            if endPage > cap || (pdfRangeMode == .all && endPage == 1 && cap > 1) {
                endPage = cap
            }
            if startPage > cap {
                startPage = cap
            }
            previewImage = rendered.0
            isRenderingPreview = false

        case .text, .url:
            previewImage = nil
            isRenderingPreview = false
        }
    }

    private func printImmediately(_ payload: SharedAppGroupStore.SharedPrintPayload) async {
        errorMessage = nil
        statusMessage = nil
        didPrintSuccessfully = false
        isPrinting = true
        progressState.fraction = 0.0
        HapticEngine.impactMedium()

        let manager = PrinterConnectionManager(settings: settings)
        let progressBox = progressState
        do {
            let escposData = try await buildESCPOSData(for: payload)
            _ = try await manager.connect(to: targetEndpoint)
            try await manager.sendPrintJob(name: payload.title, data: escposData) { progress in
                let fraction = progress.fractionCompleted
                Task { @MainActor [progressBox] in
                    progressBox.fraction = fraction
                }
            }
            await manager.disconnect()
            isPrinting = false
            progressState.fraction = 1.0
            didPrintSuccessfully = true
            statusMessage = "Sent to \(targetEndpoint.name)"
            HapticEngine.success()
        } catch {
            await manager.disconnect()
            isPrinting = false
            errorMessage = error.localizedDescription
            HapticEngine.error()
        }
    }

    private func buildESCPOSData(for payload: SharedAppGroupStore.SharedPrintPayload) async throws -> Data {
        let currentSettings = settings
        switch payload.kind {
        case .text:
            return ReceiptTemplateEngine.buildQuickNoteESCPOS(
                title: includeFilenameHeader ? payload.title : "",
                body: payload.textContent ?? "",
                includeTimestamp: includeTimestamp,
                settings: currentSettings
            )

        case .url:
            return try ReceiptTemplateEngine.buildQRLabelESCPOS(
                headline: payload.title,
                subtitle: "Scan to open link",
                qrPayload: payload.textContent,
                barcodePayload: nil,
                barcodeSymbology: .code128,
                footer: payload.textContent ?? "",
                settings: currentSettings
            )

        case .imageData:
            guard let data = payload.binaryData, let image = UIImage(data: data) else {
                throw PrinterTransportError.printerError("Could not decode shared image.")
            }
            let bitmap = await Task.detached(priority: .userInitiated) {
                UIImageRasterBridge.makeDitheredBitmap(
                    from: image,
                    paperWidth: currentSettings.paperWidth,
                    algorithm: currentSettings.defaultDithering
                )
            }.value
            guard let bitmap else {
                throw PrinterTransportError.printerError("Could not rasterize shared image.")
            }
            return ReceiptTemplateEngine.buildPhotoESCPOS(
                bitmap: bitmap,
                caption: payload.title,
                showBorderFrame: false,
                settings: currentSettings
            )

        case .pdfData:
            guard let data = payload.binaryData else {
                throw PrinterTransportError.printerError("Shared PDF data is missing.")
            }
            let pageRange = effectivePDFPageRange
            let dithering = pdfDithering
            let bitmaps = await Task.detached(priority: .userInitiated) { () -> [MonochromeBitmap] in
                guard let document = PDFDocument(data: data) else {
                    return []
                }
                let total = document.pageCount
                guard total > 0 else { return [] }
                let lower = max(1, min(pageRange.lowerBound, total))
                let upper = max(lower, min(pageRange.upperBound, total))
                var result: [MonochromeBitmap] = []
                result.reserveCapacity(upper - lower + 1)
                for pageNum in lower...upper {
                    if let grayscale = Self.renderSinglePDFPage(
                        document: document,
                        pageIndex: pageNum - 1,
                        paperWidth: currentSettings.paperWidth
                    ) {
                        result.append(DitheringEngine.dither(grayscale, algorithm: dithering))
                    }
                }
                return result
            }.value
            guard !bitmaps.isEmpty else {
                throw PrinterTransportError.printerError("Could not render PDF pages for printing.")
            }
            return ESCPOSBuilder.build(paperWidth: currentSettings.paperWidth) { builder in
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
        }
    }

    private nonisolated static func renderSinglePDFPage(
        document: PDFDocument,
        pageIndex: Int,
        paperWidth: PaperWidth
    ) -> GrayscaleImage? {
        guard let page = document.page(at: pageIndex) else {
            return nil
        }
        let boxBounds = page.bounds(for: .mediaBox)
        guard boxBounds.width > 0, boxBounds.height > 0 else {
            return nil
        }

        let targetWidth = paperWidth.dotWidth
        let rotation = ((page.rotation % 360) + 360) % 360
        let effectiveSize: CGSize
        if rotation == 90 || rotation == 270 {
            effectiveSize = CGSize(width: boxBounds.height, height: boxBounds.width)
        } else {
            effectiveSize = boxBounds.size
        }

        let scale = CGFloat(targetWidth) / effectiveSize.width
        let targetHeight = max(1, Int((effectiveSize.height * scale).rounded()))
        let bytesPerRow = targetWidth * 4
        var rgba = [UInt8](repeating: 255, count: bytesPerRow * targetHeight)

        let rendered: Bool = rgba.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: baseAddress,
                      width: targetWidth,
                      height: targetHeight,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else {
                return false
            }

            context.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
            context.fill(CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
            context.saveGState()
            context.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: context)
            context.restoreGState()
            return true
        }

        guard rendered else { return nil }
        return DitheringEngine.fromRGBA(width: targetWidth, height: targetHeight, rgba: rgba)
    }
}
#endif
