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
                        .shadow(color: .black.opacity(0.18), radius: 22, x: 0, y: 12)
                        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: appState.settings.paperWidth)
                        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: appState.selectedMode)

                        if isEditorExpanded {
                            editorCard(bindableState: Bindable(appState), scrollProxy: scrollProxy)
                                .id(editorAnchorID)
                                .transition(
                                    .asymmetric(
                                        insertion: .move(edge: .bottom).combined(with: .opacity),
                                        removal: .opacity
                                    )
                                )
                        } else {
                            editorCollapsedHint
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 84)
                    .padding(.bottom, 168)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: isEditorExpanded) { _, expanded in
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
                        scrollProxy.scrollTo(expanded ? editorAnchorID : previewAnchorID, anchor: .top)
                    }
                }
            }

            if appState.showQuickConnectPopover {
                Color.black.opacity(0.24)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                            appState.showQuickConnectPopover = false
                        }
                    }
                    .accessibilityLabel("Dismiss printer quick connect")
            }

            AdaptiveGlassContainer(spacing: 12) {
                VStack(spacing: 10) {
                    topFloatingOverlay

                    Spacer(minLength: 0)

                    toastBanner

                    bottomFloatingControls
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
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
        .fullScreenCover(isPresented: $bindableState.showSetupFlow) {
            SetupFlowView()
        }
        .task(id: photoPreviewTaskID) {
            await ensurePhotoPreviewIfNeeded()
        }
    }

    private var topFloatingOverlay: some View {
        VStack(alignment: .center, spacing: 10) {
            if appState.showQuickConnectPopover {
                QuickConnectPopoverView(namespace: glassNamespace)
                    .frame(maxWidth: horizontalSizeClass == .regular ? 460 : .infinity)
                    .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
            } else {
                HStack(spacing: 10) {
                    GlassStatusPill(
                        printerName: appState.activeEndpoint?.name ?? "Not Connected",
                        transportType: appState.activeEndpoint?.transportType,
                        health: appState.healthStatus,
                        isConnecting: isConnecting,
                        namespace: glassNamespace,
                        onTap: {
                            HapticEngine.impactLight()
                            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                                appState.showQuickConnectPopover = true
                            }
                        }
                    )

                    Spacer(minLength: 4)

                    Button {
                        HapticEngine.impactLight()
                        appState.showSettingsSheet = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .adaptiveGlassEffect(.regular, in: Circle(), interactive: true)
                    .accessibilityLabel("Printer settings")
                }
                .transition(.opacity)
            }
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
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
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
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        isEditorExpanded = false
                    }
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(previewAnchorID, anchor: .top)
                    }
                } label: {
                    Text("Done")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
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

    @ViewBuilder
    private var toastBanner: some View {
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
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 520)
        .adaptiveGlassEffect(.regular, in: Capsule(), tint: tint.opacity(0.14), interactive: true)
        .accessibilityLabel("\(message). Tap to dismiss.")
    }

    private var bottomFloatingControls: some View {
        VStack(spacing: 10) {
            modeSwitcherBar

            actionTray
        }
        .frame(maxWidth: 560)
    }

    private var modeSwitcherBar: some View {
        HStack(spacing: 4) {
            ForEach(StudioMode.allCases) { mode in
                let isSelected = appState.selectedMode == mode
                Button {
                    guard appState.selectedMode != mode else { return }
                    HapticEngine.impactLight()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                        appState.selectedMode = mode
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                        Text(mode.title)
                            .font(.caption2.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.accentColor.opacity(0.18))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.accentColor.opacity(0.32), lineWidth: 0.75)
                                )
                                .adaptiveGlassEffect(.clear, in: Capsule(), tint: Color.accentColor.opacity(0.18), interactive: true)
                                .adaptiveGlassID(mode, in: glassNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(5)
        .adaptiveGlassEffect(.regular, in: Capsule(), interactive: true)
    }

    private var actionTray: some View {
        HStack(spacing: 10) {
            Button {
                HapticEngine.impactLight()
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    isEditorExpanded.toggle()
                }
            } label: {
                Label(
                    isEditorExpanded ? "Preview" : "Edit",
                    systemImage: isEditorExpanded ? "eye" : "square.and.pencil"
                )
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 24)
            }
            .adaptiveGlassButton(prominent: false)
            .accessibilityLabel(isEditorExpanded ? "Hide editor and focus preview" : "Edit \(appState.selectedMode.title)")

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
                        Label("Print", systemImage: "printer.fill")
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
                    .frame(width: 28, height: 24)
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

    private var isConnecting: Bool {
        if case .connecting = appState.connectionState {
            return true
        }
        return false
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
            return .photo(
                image: appState.photoModel.previewImage ?? appState.photoModel.sourceImage,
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
        }
    }

    private var photoPreviewTaskID: String {
        let sourceID = appState.photoModel.sourceImage.map { String(describing: ObjectIdentifier($0)) } ?? "none"
        let hasPreview = appState.photoModel.previewImage != nil
        return "\(sourceID)-\(hasPreview)-\(appState.settings.paperWidth.rawValue)-\(appState.photoModel.ditheringAlgorithm.rawValue)"
    }

    private func ensurePhotoPreviewIfNeeded() async {
        guard let source = appState.photoModel.sourceImage,
              appState.photoModel.previewImage == nil else {
            return
        }

        let paperWidth = appState.settings.paperWidth
        let algorithm = appState.photoModel.ditheringAlgorithm
        let adjustments = appState.photoModel.adjustments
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
