import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct PrintStudioView: View {
    @Environment(AppState.self) private var appState
    @Namespace private var glassNamespace

    @State private var isEditorExpanded: Bool = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let editorAnchorID = "studioEditorCard"
    private let previewAnchorID = "studioPreviewHero"

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        ZStack {
            AtmosphericCanvas()
                .ignoresSafeArea()

            ScrollViewReader { scrollProxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 20) {
                        paperWidthIndicator
                            .id(previewAnchorID)

                        ThermalPaperPreview(
                            paperWidth: appState.settings.paperWidth,
                            content: currentPreviewContent
                        )
                        .frame(maxWidth: .infinity)
                        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: appState.settings.paperWidth)
                        .animation(.spring(response: 0.28, dampingFraction: 0.88), value: appState.selectedMode)

                        if isEditorExpanded {
                            editorCard(bindableState: Bindable(appState), scrollProxy: scrollProxy)
                                .id(editorAnchorID)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else {
                            editorCollapsedHint
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: isEditorExpanded) { _, expanded in
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(expanded ? editorAnchorID : previewAnchorID, anchor: .top)
                    }
                }
            }

            if appState.showQuickConnectPopover {
                Color.black.opacity(0.24)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            appState.showQuickConnectPopover = false
                        }
                    }
                    .accessibilityLabel("Dismiss printer quick connect")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            AdaptiveGlassContainer(spacing: 8) {
                StudioStatusHeaderView(
                    namespace: glassNamespace,
                    horizontalSizeClass: horizontalSizeClass
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 6)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AdaptiveGlassContainer(spacing: 10) {
                VStack(spacing: 8) {
                    StudioToastBannerView()

                    modeSwitcherBar

                    StudioActionTrayView(
                        isEditorExpanded: isEditorExpanded,
                        selectedModeTitle: appState.selectedMode.title,
                        onToggleEditor: {
                            HapticEngine.impactLight()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                isEditorExpanded.toggle()
                            }
                        }
                    )
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 10)
            }
        }
        .sheet(isPresented: $bindableState.showPrintersSheet) {
            PrintersDiscoverySheet()
        }
        .sheet(isPresented: $bindableState.showTroubleshooterSheet) {
            TroubleshooterSheet()
        }
        .sheet(isPresented: $bindableState.showSettingsSheet) {
            PrinterSettingsSheet()
        }
        .sheet(isPresented: $bindableState.showHistorySheet) {
            PrintHistorySheet()
        }
        .sheet(isPresented: $bindableState.showMacrosSheet) {
            QuickHardwareMacrosSheet()
        }
        .fullScreenCover(isPresented: $bindableState.showSetupFlow) {
            SetupFlowView()
        }
        .task(id: photoPreviewTaskID) {
            await ensurePhotoPreviewIfNeeded()
        }
    }

    private var paperWidthIndicator: some View {
        HStack(spacing: 6) {
            Image(systemName: "scroll")
                .font(.caption.weight(.medium))
            Text(appState.settings.paperWidth.displayName)
                .font(.caption.weight(.medium))
            if appState.settings.autoCut {
                Text("·")
                Text(appState.settings.cutMode.displayName)
                    .font(.caption)
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color(.secondarySystemGroupedBackground).opacity(0.75), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Paper format \(appState.settings.paperWidth.displayName)")
    }

    private var editorCollapsedHint: some View {
        Button {
            HapticEngine.impactLight()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                isEditorExpanded = true
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                Text("Edit \(appState.selectedMode.title)")
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Expands the editor for the current studio mode")
    }

    private func editorCard(bindableState: Bindable<AppState>, scrollProxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(editorTitle, systemImage: appState.selectedMode.systemImage)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Button {
                    HapticEngine.impactLight()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                        isEditorExpanded = false
                    }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                        scrollProxy.scrollTo(previewAnchorID, anchor: .top)
                    }
                } label: {
                    Text("Done")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Collapse editor")
            }

            Divider()

            Group {
                switch appState.selectedMode {
                case .note:
                    QuickNoteEditorView(note: bindableState.quickNote)
                case .photo:
                    PhotoPrintEditorView(
                        model: bindableState.photoModel,
                        paperWidth: appState.settings.paperWidth
                    )
                case .qrLabel:
                    QRLabelEditorView(model: bindableState.qrLabelModel)
                case .templates:
                    TemplatesGalleryView(document: bindableState.templateDocument)
                case .creative:
                    CreativeHubView(
                        selectedTool: bindableState.selectedCreativeTool,
                        drawingModel: bindableState.drawingModel,
                        bannerDocument: bindableState.bannerDocument,
                        bannerBitmapPreview: bindableState.bannerBitmapPreview,
                        puzzleModel: bindableState.puzzleModel,
                        calendarFunModel: bindableState.calendarFunModel,
                        importedFileModel: bindableState.importedFileModel,
                        paperWidth: appState.settings.paperWidth
                    )
                }
            }
        }
        .padding(16)
        .frame(maxWidth: 640)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.10), radius: 14, x: 0, y: 6)
    }

    private var modeSwitcherBar: some View {
        HStack(spacing: 2) {
            ForEach(StudioMode.allCases) { mode in
                let isSelected = appState.selectedMode == mode
                Button {
                    guard appState.selectedMode != mode else { return }
                    HapticEngine.impactLight()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        appState.selectedMode = mode
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                        Text(mode.title)
                            .font(.caption2.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 2)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.accentColor.opacity(0.20))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 0.75)
                                )
                                .matchedGeometryEffect(id: "activeStudioTab", in: glassNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(4)
        .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
    }

    private var editorTitle: String {
        switch appState.selectedMode {
        case .note:
            return "Quick Note"
        case .photo:
            return "Photo Dithering"
        case .qrLabel:
            return "QR & Barcode Label"
        case .templates:
            return "Receipt Templates"
        case .creative:
            return "Creative Studio"
        }
    }

    private var currentPreviewContent: ThermalPreviewContent {
        switch appState.selectedMode {
        case .note:
            return .note(
                title: appState.quickNote.title,
                body: appState.quickNote.body,
                includeTimestamp: appState.quickNote.includeTimestamp
            )
        case .photo:
            let previewImage: UIImage? = appState.photoModel.isPhotoboothMode
                ? (appState.photoModel.previewImage ?? appState.photoModel.photoboothImages.first ?? appState.photoModel.sourceImage)
                : (appState.photoModel.previewImage ?? appState.photoModel.sourceImage)
            return .photo(
                image: previewImage,
                caption: appState.photoModel.caption,
                showBorderFrame: appState.photoModel.showBorderFrame
            )
        case .qrLabel:
            return .qrLabel(
                headline: appState.qrLabelModel.headline,
                subtitle: appState.qrLabelModel.subtitle,
                qrPayload: appState.qrLabelModel.resolvedQRPayload,
                barcodePayload: appState.qrLabelModel.resolvedBarcodePayload,
                barcodeSymbology: appState.qrLabelModel.barcodeSymbology,
                footer: appState.qrLabelModel.footer
            )
        case .templates:
            return .template(appState.templateDocument)
        case .creative:
            return creativePreviewContent
        }
    }

    private var creativePreviewContent: ThermalPreviewContent {
        let paperWidth = appState.settings.paperWidth

        switch appState.selectedCreativeTool {
        case .draw:
            return .drawing(
                image: appState.drawingModel.previewImage,
                title: appState.drawingModel.title
            )
        case .banner:
            return .banner(
                document: appState.bannerDocument,
                bitmapImage: appState.bannerBitmapPreview
            )
        case .puzzle:
            return .puzzle(
                puzzle: appState.puzzleModel.currentPuzzle,
                includeSolution: appState.puzzleModel.includeSolution
            )
        case .calendarFun:
            return calendarFunPreviewContent(paperWidth: paperWidth)
        case .fileImport:
            let file = appState.importedFileModel
            let isPDF = file.kind == .pdf
            let pageSummary: String
            if isPDF, file.pdfPageCount > 0 {
                if file.startPage == file.endPage {
                    pageSummary = "Page \(file.startPage) of \(file.pdfPageCount)"
                } else {
                    pageSummary = "Pages \(file.startPage)–\(file.endPage) of \(file.pdfPageCount)"
                }
            } else if file.kind == .text {
                let lineCount = file.textContent.isEmpty
                    ? 0
                    : file.textContent.split(separator: "\n", omittingEmptySubsequences: false).count
                pageSummary = "\(lineCount) \(lineCount == 1 ? "line" : "lines") · \(file.textContent.count) chars"
            } else {
                pageSummary = "No file selected"
            }
            return .importedFile(
                fileName: file.fileName.isEmpty ? "No file selected" : file.fileName,
                isPDF: isPDF,
                previewImage: file.previewImage,
                textContent: file.textContent,
                pageSummary: pageSummary
            )
        }
    }

    private func calendarFunPreviewContent(paperWidth: PaperWidth) -> ThermalPreviewContent {
        let model = appState.calendarFunModel
        let columns = paperWidth.charactersPerLineFontA

        switch model.kind {
        case .monthCalendar:
            var lines = ThermalCalendarEngine.calendarLines(
                year: model.year,
                month: model.month,
                highlightDay: nil,
                paperWidth: paperWidth
            )
            if model.includeNotesLines {
                let rule = String(repeating: "_", count: max(12, columns - 2))
                lines.append("")
                lines.append("NOTES:")
                lines.append(rule)
                lines.append(rule)
            }
            let monthName = Self.monthSymbol(for: model.month)
            return .calendarFun(
                lines: lines,
                title: model.calendarTitle.isEmpty ? "\(monthName.uppercased()) \(model.year)" : model.calendarTitle,
                subtitle: "\(monthName) \(model.year)"
            )
        case .weeklyPlanner:
            return .calendarFun(
                lines: ThermalCalendarEngine.weeklyPlannerLines(weekTitle: model.weekTitle, paperWidth: paperWidth),
                title: model.weekTitle.isEmpty ? "WEEKLY PLANNER" : model.weekTitle,
                subtitle: "Mon–Sun Checklist"
            )
        case .billSplitter:
            let breakdown = ThermalCalendarEngine.computeBillSplit(model.billSplit)
            let safePeople = max(1, model.billSplit.peopleCount)
            var lines: [String] = [
                TextLayoutEngine.formatColumns(
                    left: "Subtotal",
                    right: Self.currencyString(breakdown.subtotal),
                    totalColumns: columns
                ),
                TextLayoutEngine.formatColumns(
                    left: "Tip (\(Int(max(0, model.billSplit.tipPercent).rounded()))%)",
                    right: Self.currencyString(breakdown.tipAmount),
                    totalColumns: columns
                ),
                TextLayoutEngine.horizontalRule(columns: columns),
                TextLayoutEngine.formatColumns(
                    left: "TOTAL",
                    right: Self.currencyString(breakdown.total),
                    totalColumns: columns
                ),
                TextLayoutEngine.formatColumns(
                    left: "Split",
                    right: "\(safePeople) \(safePeople == 1 ? "person" : "people")",
                    totalColumns: columns
                ),
                TextLayoutEngine.formatColumns(
                    left: "PER PERSON",
                    right: Self.currencyString(breakdown.perPerson),
                    totalColumns: columns
                )
            ]
            let payer = model.billSplit.pickedPayerName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !payer.isEmpty {
                lines.append(TextLayoutEngine.horizontalRule(columns: columns))
                lines.append("Picked to pay: \(payer)")
            }
            return .calendarFun(
                lines: lines,
                title: model.billSplit.title.isEmpty ? "BILL SPLIT" : model.billSplit.title,
                subtitle: "Tip & Split Receipt"
            )
        case .fortuneSlip:
            let fortune = model.currentFortune
            var lines = TextLayoutEngine.wrap("\"\(fortune.quote)\"", maxColumns: columns)
            if !fortune.author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("")
                lines.append("- \(fortune.author)")
            }
            if !fortune.luckyNumbers.isEmpty {
                lines.append(TextLayoutEngine.horizontalRule(columns: columns))
                let nums = fortune.luckyNumbers.map(String.init).joined(separator: "  ")
                lines.append("Lucky: \(nums)")
            }
            return .calendarFun(
                lines: lines,
                title: "FORTUNE SLIP",
                subtitle: fortune.mood
            )
        }
    }

    private static let monthNames: [String] = Calendar(identifier: .gregorian).monthSymbols

    private static func monthSymbol(for month: Int) -> String {
        let clamped = min(12, max(1, month))
        guard monthNames.indices.contains(clamped - 1) else {
            return "Month \(clamped)"
        }
        return monthNames[clamped - 1]
    }

    private static func currencyString(_ amount: Double) -> String {
        String(format: "$%.2f", amount)
    }

    private var photoPreviewTaskID: String {
        let sourceID = appState.photoModel.sourceImage.map { String(describing: ObjectIdentifier($0)) } ?? "none"
        let hasPreview = appState.photoModel.previewImage != nil
        return "\(sourceID)-\(hasPreview)-\(appState.settings.paperWidth.rawValue)-\(appState.photoModel.ditheringAlgorithm.rawValue)-\(appState.photoModel.isPhotoboothMode)"
    }

    private func ensurePhotoPreviewIfNeeded() async {
        guard !appState.photoModel.isPhotoboothMode,
              let source = appState.photoModel.sourceImage,
              appState.photoModel.previewImage == nil else {
            return
        }

        let paperWidth = appState.settings.paperWidth
        let algorithm = appState.photoModel.ditheringAlgorithm
        var adjustments = appState.photoModel.adjustments
        adjustments.gamma *= appState.settings.printDarkness.gammaValue
        let expectedID = ObjectIdentifier(source)

        let preview = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let bitmap = UIImageRasterBridge.makeDitheredBitmap(
                from: source,
                paperWidth: paperWidth,
                algorithm: algorithm,
                options: adjustments
            ) else {
                return nil
            }
            return UIImageRasterBridge.makePreviewImage(from: bitmap)
        }.value

        guard !Task.isCancelled,
              let preview,
              appState.photoModel.sourceImage.map(ObjectIdentifier.init) == expectedID,
              appState.photoModel.previewImage == nil else {
            return
        }

        appState.photoModel.previewImage = preview
    }
}

private struct StudioStatusHeaderView: View {
    @Environment(AppState.self) private var appState
    let namespace: Namespace.ID
    let horizontalSizeClass: UserInterfaceSizeClass?

    var body: some View {
        VStack(alignment: .center, spacing: 8) {
            if appState.showQuickConnectPopover {
                QuickConnectPopoverView(namespace: namespace)
                    .frame(maxWidth: horizontalSizeClass == .regular ? 460 : .infinity)
                    .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
            } else {
                HStack(spacing: 6) {
                    GlassStatusPill(
                        printerName: appState.activeEndpoint?.name ?? "Not Connected",
                        transportType: appState.activeEndpoint?.transportType,
                        health: appState.healthStatus,
                        isConnecting: isConnecting,
                        namespace: namespace,
                        onTap: {
                            HapticEngine.impactLight()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                                appState.showQuickConnectPopover = true
                            }
                        }
                    )

                    Spacer(minLength: 4)

                    headerIconButton(
                        systemImage: "clock.arrow.circlepath",
                        accessibilityLabel: "Print history"
                    ) {
                        HapticEngine.impactLight()
                        appState.showHistorySheet = true
                    }

                    headerIconButton(
                        systemImage: "bolt.fill",
                        accessibilityLabel: "Quick hardware macros"
                    ) {
                        HapticEngine.impactLight()
                        appState.showMacrosSheet = true
                    }

                    headerIconButton(
                        systemImage: "gearshape.fill",
                        accessibilityLabel: "Printer settings"
                    ) {
                        HapticEngine.impactLight()
                        appState.showSettingsSheet = true
                    }
                }
                .transition(.opacity)
            }
        }
    }

    private func headerIconButton(
        systemImage: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .adaptiveGlassEffect(.regular, in: Circle(), interactive: true)
        .accessibilityLabel(accessibilityLabel)
    }

    private var isConnecting: Bool {
        if case .connecting = appState.connectionState {
            return true
        }
        return false
    }
}

private struct StudioToastBannerView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if let errorMessage = appState.lastErrorMessage {
            toastPill(
                message: errorMessage,
                systemImage: "exclamationmark.triangle.fill",
                tint: .red
            ) {
                appState.lastErrorMessage = nil
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let statusMessage = appState.statusToastMessage {
            toastPill(
                message: statusMessage,
                systemImage: "checkmark.circle.fill",
                tint: .green
            ) {
                appState.statusToastMessage = nil
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func toastPill(
        message: String,
        systemImage: String,
        tint: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        Button(action: onDismiss) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                Text(message)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 520)
        .adaptiveGlassEffect(.regular, in: Capsule(), tint: tint.opacity(0.14), interactive: true)
        .accessibilityLabel("\(message). Tap to dismiss.")
    }
}

private struct StudioActionTrayView: View {
    @Environment(AppState.self) private var appState
    let isEditorExpanded: Bool
    let selectedModeTitle: String
    let onToggleEditor: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleEditor) {
                Label(
                    isEditorExpanded ? "Preview" : "Edit",
                    systemImage: isEditorExpanded ? "eye" : "square.and.pencil"
                )
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 24)
            }
            .adaptiveGlassButton(prominent: false)
            .accessibilityLabel(isEditorExpanded ? "Hide editor and focus preview" : "Edit \(selectedModeTitle)")

            Menu {
                ForEach(1...10, id: \.self) { count in
                    Button {
                        HapticEngine.impactLight()
                        appState.printCopies = count
                    } label: {
                        HStack {
                            Text(count == 1 ? "1 copy" : "\(count) copies")
                            if appState.printCopies == count {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text("\(appState.printCopies)×")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Capsule())
                    .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
            }
            .disabled(appState.isPrinting)
            .opacity(appState.isPrinting ? 0.48 : 1.0)
            .accessibilityLabel("Print copies: \(appState.printCopies)")

            Button {
                HapticEngine.impactMedium()
                Task {
                    await appState.printCurrentStudioDocument()
                }
            } label: {
                Group {
                    if appState.isPrinting {
                        HStack(spacing: 8) {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .controlSize(.small)
                                .tint(.white)
                            Text(printProgressLabel)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                    } else {
                        Label(
                            appState.printCopies > 1 ? "Print ×\(appState.printCopies)" : "Print",
                            systemImage: "printer.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 24)
            }
            .adaptiveGlassButton(prominent: true, tint: .blue)
            .disabled(appState.isPrinting)
            .accessibilityLabel(appState.isPrinting ? "Printing \(printProgressLabel)" : "Print current document")

            Button {
                HapticEngine.impactLight()
                Task {
                    await appState.feedAndCut()
                }
            } label: {
                Image(systemName: "scissors")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 24, height: 24)
            }
            .adaptiveGlassButton(prominent: false)
            .disabled(appState.isPrinting)
            .accessibilityLabel("Feed and cut paper")
        }
    }

    private var printProgressLabel: String {
        guard let progress = appState.activeJobProgress, progress.totalBytes > 0 else {
            return "Printing..."
        }
        let percentage = min(100, max(0, Int((progress.fractionCompleted * 100.0).rounded())))
        return "\(percentage)%"
    }
}
