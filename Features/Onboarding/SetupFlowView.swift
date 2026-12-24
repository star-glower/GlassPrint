import SwiftUI
#if canImport(ExternalAccessory)
import ExternalAccessory
#endif

/// Guided 4-step printer setup flow over the atmospheric Liquid Glass canvas.
/// Re-runnable from Quick Connect and Settings, and designed to work gracefully
/// even when an Epson TM-m30 is already connected.
/// Uses a local sheet binding for `TroubleshooterSheet` so it never collides with
/// `PrintStudioView`'s `.sheet` modifiers.
public struct SetupFlowView: View {
    @Environment(AppState.self) private var appState
    @Namespace private var setupNamespace

    @State private var currentStep: SetupStep = .welcome
    @State private var movingForward: Bool = true
    @State private var showLocalTroubleshooter: Bool = false

    @State private var isOpeningBluetoothPicker: Bool = false
    @State private var bluetoothErrorMessage: String?

    @State private var manualName: String = ""
    @State private var manualHost: String = ""
    @State private var manualPortText: String = "9100"
    @State private var manualValidationError: String?
    @State private var isSubmittingManual: Bool = false

    public init() {}

    public var body: some View {
        ZStack {
            AtmosphericCanvas()
                .ignoresSafeArea()

            AdaptiveGlassContainer(spacing: 12) {
                VStack(spacing: 0) {
                    topProgressBar
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 8)

                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 16) {
                                Color.clear
                                    .frame(height: 1)
                                    .id("setupTop")

                                stepContent(bindableState: Bindable(appState))
                                    .id(currentStep)
                                    .transition(stepTransition)
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 120)
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: currentStep) { _, _ in
                            withAnimation(.easeOut(duration: 0.25)) {
                                proxy.scrollTo("setupTop", anchor: .top)
                            }
                        }
                    }
                }
                .overlay(alignment: .bottom) {
                    bottomNavigationBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }
            }
        }
        .sheet(isPresented: $showLocalTroubleshooter) {
            TroubleshooterSheet()
        }
        .task {
            await appState.autoDetectAndConnectIfAvailable()
            await appState.refreshDiscovery()
        }
    }

    // MARK: - Navigation Chrome (Floating Liquid Glass)

    private var topProgressBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Text("Step \(currentStep.rawValue + 1) of \(SetupStep.allCases.count)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)

                HStack(spacing: 5) {
                    ForEach(SetupStep.allCases) { step in
                        Capsule()
                            .fill(step == currentStep ? Color.blue : (step.rawValue < currentStep.rawValue ? Color.green.opacity(0.75) : Color.primary.opacity(0.18)))
                            .frame(width: step == currentStep ? 22 : 8, height: 6)
                            .animation(.spring(response: 0.32, dampingFraction: 0.8), value: currentStep)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
            .adaptiveGlassID("setupStepPill", in: setupNamespace)

            Spacer()

            Button {
                HapticEngine.impactLight()
                appState.completeSetup()
            } label: {
                Text("Skip")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .adaptiveGlassEffect(.regular, in: Capsule(), interactive: true)
            .accessibilityLabel("Skip setup flow")
        }
    }

    private var bottomNavigationBar: some View {
        HStack(spacing: 12) {
            if currentStep != .welcome {
                Button {
                    HapticEngine.impactLight()
                    goToStep(currentStep.previous)
                } label: {
                    Label("Back", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
                .buttonStyle(SetupBarCapsuleButtonStyle(prominent: false))
                .transition(.opacity.combined(with: .move(edge: .leading)))
            }

            Spacer(minLength: 0)

            if currentStep == .shareReady {
                Button {
                    HapticEngine.success()
                    appState.completeSetup()
                } label: {
                    Label("Start Printing", systemImage: "printer.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .padding(.horizontal, 16)
                }
                .buttonStyle(SetupBarCapsuleButtonStyle(prominent: true, tint: .green))
            } else {
                Button {
                    HapticEngine.impactMedium()
                    goToStep(currentStep.next)
                } label: {
                    HStack(spacing: 6) {
                        Text("Continue")
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                }
                .buttonStyle(SetupBarCapsuleButtonStyle(prominent: true, tint: .blue))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
        .adaptiveGlassID("setupBottomBar", in: setupNamespace)
    }

    // MARK: - Step Routing

    @ViewBuilder
    private func stepContent(bindableState: Bindable<AppState>) -> some View {
        switch currentStep {
        case .welcome:
            welcomeStep
        case .connectVerify:
            connectVerifyStep
        case .paperAndTest:
            paperAndTestStep(settings: bindableState.settings)
        case .shareReady:
            shareReadyStep
        }
    }

    // MARK: - Step 1: Welcome & Live Detection

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(
                eyebrow: "GlassPrint Setup",
                title: "Welcome to GlassPrint",
                subtitle: "Direct native ESC/POS printing for Epson TM-m30 (M335B / 112) with zero proprietary SDKs."
            )

            if case .connected(let endpoint) = appState.connectionState {
                connectedHeroCard(endpoint: endpoint)
            } else if case .connecting(let endpoint) = appState.connectionState {
                connectingCard(endpoint: endpoint)
            } else {
                quickTransportPickerCards
            }

            if let errorMessage = appState.lastErrorMessage {
                inlineNotice(message: errorMessage, icon: "exclamationmark.triangle.fill", color: .orange)
            }

            featureHighlightsCard
        }
    }

    private func connectedHeroCard(endpoint: PrinterEndpoint) -> some View {
        let severityColor = colorForSeverity(appState.healthStatus.badge.severity)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.green.opacity(0.18))
                        .frame(width: 48, height: 48)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Epson TM-m30 Already Connected")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text("Live connection detected and ready to verify or configure.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack(spacing: 10) {
                Image(systemName: endpoint.transportType.systemImageName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.green)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(endpoint.name)
                        .font(.subheadline.weight(.semibold))
                    Text(endpoint.endpointSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(transportBadgeTitle(for: endpoint.transportType))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.14), in: Capsule())
            }

            HStack(spacing: 8) {
                Circle()
                    .fill(severityColor)
                    .frame(width: 8, height: 8)

                Text(appState.healthStatus.badge.displayTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(severityColor)

                Text("•")
                    .foregroundStyle(.tertiary)

                Text(appState.healthStatus.summaryMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(severityColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(spacing: 8) {
                Button {
                    HapticEngine.impactMedium()
                    goToStep(.paperAndTest)
                } label: {
                    Label("Continue with Connected Printer", systemImage: "arrow.right.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                Button {
                    HapticEngine.impactLight()
                    goToStep(.connectVerify)
                } label: {
                    Label("Choose Different Printer", systemImage: "arrow.left.arrow.right")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(18)
        .background(cardBackground(tint: .green.opacity(0.07)), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.green.opacity(0.28), lineWidth: 1.2)
        )
    }

    private func connectingCard(endpoint: PrinterEndpoint) -> some View {
        HStack(spacing: 14) {
            ProgressView()
                .controlSize(.regular)

            VStack(alignment: .leading, spacing: 3) {
                Text("Detecting \(endpoint.name)...")
                    .font(.headline)
                Text("Checking \(endpoint.endpointSummary) and polling DLE EOT status.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(18)
        .background(cardBackground(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(cardStroke)
    }

    private var quickTransportPickerCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose How to Connect")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.horizontal, 4)

            transportOptionCard(
                icon: PrinterTransportType.bluetoothMFi.systemImageName,
                accent: .blue,
                title: "Bluetooth MFi (com.epson.escpos)",
                subtitle: "Best for direct iPhone/iPad pairing with your TM-m30."
            ) {
                HapticEngine.impactLight()
                goToStep(.connectVerify)
            }

            transportOptionCard(
                icon: PrinterTransportType.lanTCP.systemImageName,
                accent: .indigo,
                title: "Wi-Fi / Ethernet (TCP 9100)",
                subtitle: "Fast Bonjour discovery, subnet scan, or manual IP entry."
            ) {
                HapticEngine.impactLight()
                goToStep(.connectVerify)
            }

            transportOptionCard(
                icon: PrinterTransportType.simulatorMock.systemImageName,
                accent: .purple,
                title: "Simulator Mock Printer",
                subtitle: "Try every template, receipt preview, and status badge without hardware."
            ) {
                HapticEngine.impactLight()
                Task {
                    await appState.toggleSimulatorMock(true)
                }
            }
        }
    }

    private func transportOptionCard(
        icon: String,
        accent: Color,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: icon)
                        .font(.title3)
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(cardBackground(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(cardStroke)
        }
        .buttonStyle(.plain)
    }

    private var featureHighlightsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            highlightRow(icon: "bolt.horizontal.fill", color: .blue, text: "Raw ESC/POS commands — zero third-party SDK bloat")
            highlightRow(icon: "waveform.path.ecg", color: .green, text: "Live DLE EOT 1..4 cover, paper & cutter monitoring")
            highlightRow(icon: "square.and.arrow.up", color: .indigo, text: "Print PDFs & text files directly from the iOS Share Sheet")
        }
        .padding(16)
        .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(cardStroke)
    }

    private func highlightRow(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .frame(width: 22)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Step 2: Connect & Verify TM-m30

    private var connectVerifyStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            stepHeader(
                eyebrow: "Connection",
                title: "Connect & Verify TM-m30",
                subtitle: "Pick your Bluetooth MFi or LAN printer, run a subnet scan, or check live hardware status."
            )

            liveHealthStripCard

            bluetoothSetupCard

            lanDiscoverySetupCard

            simulatorMockSetupCard
        }
    }

    private var liveHealthStripCard: some View {
        let color = colorForSeverity(appState.healthStatus.badge.severity)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 9, height: 9)

                Text("DLE EOT 1..4 Health")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Spacer()

                Text(appState.healthStatus.badge.displayTitle)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(color.opacity(0.12), in: Capsule())
            }

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.activeEndpoint?.name ?? "No printer selected")
                        .font(.subheadline.weight(.semibold))
                    Text(appState.healthStatus.summaryMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    HapticEngine.impactLight()
                    showLocalTroubleshooter = true
                } label: {
                    Label("Open Troubleshooter", systemImage: "wrench.and.screwdriver")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(15)
        .background(cardBackground(tint: color.opacity(0.05)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(color.opacity(0.24), lineWidth: 1)
        )
    }

    private var bluetoothSetupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Bluetooth MFi (com.epson.escpos)", systemImage: PrinterTransportType.bluetoothMFi.systemImageName)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    HapticEngine.impactLight()
                    Task {
                        await appState.refreshDiscovery()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Refresh Bluetooth printers")
            }

            if appState.discoveredBluetoothPrinters.isEmpty {
                Text("No paired TM-m30 accessories currently connected.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(appState.discoveredBluetoothPrinters) { printer in
                        selectablePrinterRow(printer)
                    }
                }
            }

            Button {
                HapticEngine.impactLight()
                openBluetoothPicker()
            } label: {
                HStack {
                    if isOpeningBluetoothPicker {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "plus.circle")
                    }
                    Text("Pair Bluetooth Printer")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            .disabled(isOpeningBluetoothPicker)

            if let bluetoothErrorMessage {
                inlineNotice(message: bluetoothErrorMessage, icon: "exclamationmark.circle.fill", color: .orange)
            }

            Text("iOS pairing: Settings > Bluetooth > TM-m30. Confirm the printer is in MFi Bluetooth mode.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(cardStroke)
    }

    private var lanDiscoverySetupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("LAN / Wi-Fi (TCP 9100)", systemImage: PrinterTransportType.lanTCP.systemImageName)
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }

            Button {
                HapticEngine.impactLight()
                Task {
                    await appState.runSubnetScan()
                }
            } label: {
                HStack {
                    if appState.isScanningSubnet {
                        ProgressView()
                            .controlSize(.small)
                        Text("Scanning Wi-Fi Subnet...")
                    } else {
                        Image(systemName: "dot.radiowaves.left.and.right")
                        Text("Scan Wi-Fi Subnet")
                    }
                    Spacer()
                    if appState.isScanningSubnet {
                        Text("\(Int((appState.subnetScanProgress * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.bordered)
            .disabled(appState.isScanningSubnet)

            if appState.isScanningSubnet {
                ProgressView(value: min(max(appState.subnetScanProgress, 0), 1))
                    .progressViewStyle(.linear)
                    .tint(.blue)
            }

            if appState.discoveredLANPrinters.isEmpty {
                Text("No Bonjour LAN printers found yet. Scan your subnet or enter an IP address below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(appState.discoveredLANPrinters) { printer in
                        selectablePrinterRow(printer)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Manual IP:9100 Connect")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                TextField("Printer Name (optional)", text: $manualName)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()

                HStack(spacing: 8) {
                    TextField("192.168.1.50", text: $manualHost)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("9100", text: $manualPortText)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(width: 78)
                }

                if let manualValidationError {
                    Text(manualValidationError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Button {
                    HapticEngine.impactMedium()
                    submitManualPrinter()
                } label: {
                    HStack {
                        if isSubmittingManual {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "network")
                        }
                        Text("Connect & Save IP")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .disabled(isSubmittingManual)
            }
        }
        .padding(16)
        .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(cardStroke)
    }

    private var simulatorMockSetupCard: some View {
        HStack(spacing: 12) {
            Image(systemName: PrinterTransportType.simulatorMock.systemImageName)
                .font(.title3)
                .foregroundStyle(appState.settings.useSimulatorMock ? .blue : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text("Simulator Mock Printer")
                    .font(.subheadline.weight(.semibold))
                Text("Virtual TM-m30 for testing receipts and status states without hardware.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("Simulator Mock Printer", isOn: mockToggleBinding)
                .labelsHidden()
                .tint(.blue)
        }
        .padding(16)
        .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(cardStroke)
    }

    private func selectablePrinterRow(_ printer: PrinterEndpoint) -> some View {
        let isConnected = {
            if case .connected(let endpoint) = appState.connectionState {
                return endpoint.id == printer.id
            }
            return false
        }()
        let isConnecting = {
            if case .connecting(let endpoint) = appState.connectionState {
                return endpoint.id == printer.id
            }
            return false
        }()

        return Button {
            HapticEngine.impactLight()
            Task {
                await appState.connect(to: printer)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: printer.transportType.systemImageName)
                    .font(.subheadline)
                    .foregroundStyle(isConnected ? .green : .blue)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(printer.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(printer.endpointSummary)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if isConnected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else if isConnecting {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("Connect")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                (isConnected ? Color.green.opacity(0.12) : Color.primary.opacity(0.05)),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 3: Paper Width, Cutter & Test Receipt

    private func paperAndTestStep(settings: Binding<PrinterSettings>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            stepHeader(
                eyebrow: "Calibration",
                title: "Paper Width, Cutter & Test",
                subtitle: "Match the roll installed inside your TM-m30 and print a quick verification slip."
            )

            VStack(alignment: .leading, spacing: 12) {
                Text("Paper Roll Width")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                HStack(spacing: 12) {
                    paperWidthCard(
                        width: .mm80,
                        subtitle: "576 dots • 48 cols",
                        visualFraction: 1.0,
                        isSelected: settings.wrappedValue.paperWidth == .mm80
                    ) {
                        HapticEngine.impactLight()
                        settings.wrappedValue.paperWidth = .mm80
                    }

                    paperWidthCard(
                        width: .mm58,
                        subtitle: "420 dots • 35 cols",
                        visualFraction: 0.72,
                        isSelected: settings.wrappedValue.paperWidth == .mm58
                    ) {
                        HapticEngine.impactLight()
                        settings.wrappedValue.paperWidth = .mm58
                    }
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                Toggle("Auto-Cut After Printing", isOn: settings.autoCut)
                    .font(.subheadline.weight(.medium))
                    .tint(.blue)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Cut Mode")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Picker("Cut Mode", selection: settings.cutMode) {
                        ForEach(CutMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!settings.wrappedValue.autoCut)
                }

                Stepper(value: extraFeedLinesBinding(settings: settings), in: 0...10) {
                    HStack {
                        Text("Extra Feed Lines")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(settings.wrappedValue.extraFeedLinesBeforeCut)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Default Dithering")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Picker("Default Dithering", selection: settings.defaultDithering) {
                            ForEach(DitheringAlgorithm.allCases) { algorithm in
                                Text(algorithm.displayName).tag(algorithm)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }

                    Text(ditheringSummary(settings.wrappedValue.defaultDithering))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(cardStroke)

            VStack(alignment: .leading, spacing: 10) {
                Button {
                    HapticEngine.impactMedium()
                    Task {
                        await appState.printTestPage()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if appState.isPrinting {
                            ProgressView()
                                .controlSize(.small)
                            Text("Printing Test Receipt...")
                        } else {
                            Image(systemName: "doc.text.magnifyingglass")
                            Text("Print Test Receipt")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .disabled(appState.isPrinting)

                if let errorMessage = appState.lastErrorMessage {
                    inlineNotice(message: errorMessage, icon: "exclamationmark.triangle.fill", color: .orange)
                } else if let toastMessage = appState.statusToastMessage {
                    inlineNotice(message: toastMessage, icon: "checkmark.circle.fill", color: .green)
                } else {
                    Text("Prints alignment borders, Font A/B samples, and your active TM-m30 endpoint details.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(cardStroke)
        }
    }

    private func paperWidthCard(
        width: PaperWidth,
        subtitle: String,
        visualFraction: CGFloat,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                        .frame(height: 54)

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white)
                        .overlay(
                            VStack(spacing: 4) {
                                Capsule().fill(Color.black.opacity(0.28)).frame(height: 3)
                                Capsule().fill(Color.black.opacity(0.16)).frame(height: 2)
                                Capsule().fill(Color.black.opacity(0.16)).frame(height: 2)
                            }
                            .padding(.horizontal, 8)
                        )
                        .frame(width: 92 * visualFraction, height: 38)
                        .shadow(color: .black.opacity(0.12), radius: 4, x: 0, y: 2)
                }

                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Text("\(width.millimeterWidth)mm")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.blue)
                        }
                    }

                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(
                isSelected ? Color.blue.opacity(0.12) : Color.primary.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? Color.blue.opacity(0.65) : Color.primary.opacity(0.10), lineWidth: isSelected ? 1.8 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 4: Share Sheet Menu Setup & Ready

    private var shareReadyStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            stepHeader(
                eyebrow: "Share Sheet",
                title: "Print PDFs & Text Anywhere",
                subtitle: "Send PDFs and .txt / .md / .rtf files straight to your TM-m30 from the iOS Share Sheet menu."
            )

            // Stylized Share Sheet action mockup
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    appBadge(icon: "folder.fill", title: "Files", color: .blue)
                    appBadge(icon: "safari.fill", title: "Safari", color: .cyan)
                    appBadge(icon: "envelope.fill", title: "Mail", color: .indigo)
                    appBadge(icon: "note.text", title: "Notes", color: .orange)
                }

                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.blue.opacity(0.15))
                            .frame(width: 40, height: 40)
                        Image(systemName: "printer.fill")
                            .foregroundStyle(.blue)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Print with GlassPrint")
                            .font(.subheadline.weight(.semibold))
                        Text("PDF, .txt, .md, and .rtf files • Auto-detects TM-m30")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.green)
                }
                .padding(12)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(16)
            .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(cardStroke)

            // Pin to favorites instructions
            VStack(alignment: .leading, spacing: 10) {
                Label("Pin to Share Sheet Favorites", systemImage: "pin.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.blue)

                instructionStep(number: 1, text: "Open any PDF, .txt, .md, or .rtf file in Files, Safari, Mail, or Notes.")
                instructionStep(number: 2, text: "Tap Share, then scroll down to the actions list.")
                instructionStep(number: 3, text: "Tap Edit Actions, then tap + Print with GlassPrint to pin it to your Favorites.")
            }
            .padding(16)
            .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(cardStroke)

            // Readiness summary
            readinessSummaryCard
        }
    }

    private func appBadge(icon: String, title: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func instructionStep(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.blue)
                .frame(width: 22, height: 22)
                .background(Color.blue.opacity(0.14), in: Circle())

            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var readinessSummaryCard: some View {
        let color = colorForSeverity(appState.healthStatus.badge.severity)

        return HStack(spacing: 12) {
            Image(systemName: appState.activeEndpoint?.transportType.systemImageName ?? "printer.dotmatrix")
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(appState.activeEndpoint?.name ?? "Ready to Print")
                    .font(.subheadline.weight(.semibold))
                Text("\(appState.settings.paperWidth.displayName) • \(appState.settings.autoCut ? appState.settings.cutMode.displayName : "No Auto-Cut") • \(appState.settings.defaultDithering.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Circle()
                .fill(color)
                .frame(width: 9, height: 9)
        }
        .padding(14)
        .background(cardBackground(tint: color.opacity(0.06)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(color.opacity(0.24), lineWidth: 1)
        )
    }

    // MARK: - Shared UI Helpers

    private func stepHeader(eyebrow: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.blue)
                .textCase(.uppercase)

            Text(title)
                .font(.title2.weight(.bold))
                .foregroundStyle(.primary)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    private func inlineNotice(message: String, icon: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(color)
                .padding(.top, 2)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func cardBackground(tint: Color? = nil) -> some ShapeStyle {
        if let tint {
            return AnyShapeStyle(tint.opacity(1.0))
        }
        return AnyShapeStyle(.regularMaterial)
    }

    private var cardStroke: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
    }

    private var stepTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    // MARK: - Actions & Bindings

    private var mockToggleBinding: Binding<Bool> {
        Binding(
            get: { appState.settings.useSimulatorMock },
            set: { newValue in
                HapticEngine.impactLight()
                Task {
                    await appState.toggleSimulatorMock(newValue)
                }
            }
        )
    }

    private func extraFeedLinesBinding(settings: Binding<PrinterSettings>) -> Binding<Int> {
        Binding(
            get: { Int(settings.wrappedValue.extraFeedLinesBeforeCut) },
            set: { newValue in
                settings.wrappedValue.extraFeedLinesBeforeCut = UInt8(min(max(newValue, 0), 10))
            }
        )
    }

    private func goToStep(_ target: SetupStep) {
        guard target != currentStep else { return }
        movingForward = target.rawValue > currentStep.rawValue
        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
            currentStep = target
        }
    }

    private func openBluetoothPicker() {
        #if canImport(ExternalAccessory)
        bluetoothErrorMessage = nil
        isOpeningBluetoothPicker = true
        Task { @MainActor in
            defer { isOpeningBluetoothPicker = false }
            do {
                try await ExternalAccessoryTransport.presentBluetoothAccessoryPicker()
                await appState.refreshDiscovery()
            } catch {
                bluetoothErrorMessage = error.localizedDescription
            }
        }
        #else
        bluetoothErrorMessage = "Bluetooth MFi accessory pairing is only available on iOS devices."
        #endif
    }

    private func submitManualPrinter() {
        let trimmedHost = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPort = manualPortText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = manualName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedHost.isEmpty else {
            manualValidationError = "Enter an IP address or hostname."
            HapticEngine.warning()
            return
        }

        let portString = trimmedPort.isEmpty ? "9100" : trimmedPort
        guard let parsedPort = UInt16(portString), parsedPort > 0 else {
            manualValidationError = "Port must be between 1 and 65535."
            HapticEngine.warning()
            return
        }

        manualValidationError = nil
        let resolvedName = trimmedName.isEmpty ? "TM-m30 (\(trimmedHost))" : trimmedName

        isSubmittingManual = true
        Task { @MainActor in
            defer { isSubmittingManual = false }
            await appState.addManualPrinter(name: resolvedName, host: trimmedHost, port: parsedPort)
            if appState.lastErrorMessage == nil {
                manualName = ""
                manualHost = ""
                manualPortText = "9100"
            }
        }
    }

    private func transportBadgeTitle(for transport: PrinterTransportType) -> String {
        switch transport {
        case .bluetoothMFi:
            return "Bluetooth MFi"
        case .lanTCP:
            return "Wi-Fi TCP 9100"
        case .simulatorMock:
            return "Simulator Mock"
        }
    }

    private func colorForSeverity(_ severity: HealthSeverity) -> Color {
        switch severity {
        case .good:
            return .green
        case .warning:
            return .orange
        case .critical:
            return .red
        case .neutral:
            return .secondary
        }
    }

    private func ditheringSummary(_ algorithm: DitheringAlgorithm) -> String {
        switch algorithm {
        case .atkinson:
            return "Crisp high-contrast detail ideal for thermal receipts and photos."
        case .floydSteinberg:
            return "Smooth tonal gradients across mid-tones."
        case .bayer4x4:
            return "Ordered retro halftone grid ideal for stylized art and shading."
        case .sierraLite:
            return "Fast, clean error diffusion balancing detail and contrast."
        case .threshold:
            return "Sharp black-and-white output ideal for PDFs, logos, and text."
        }
    }
}

private struct SetupBarCapsuleButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var tint: Color = .blue

    func makeBody(configuration: Configuration) -> some View {
        let foreground: Color = prominent ? .white : .primary
        let fillColor: Color = prominent
            ? tint.opacity(configuration.isPressed ? 0.78 : 0.94)
            : Color.primary.opacity(configuration.isPressed ? 0.20 : 0.10)
        let borderColor: Color = prominent
            ? Color.white.opacity(0.24)
            : Color.primary.opacity(0.14)

        return configuration.label
            .foregroundStyle(foreground)
            .background(Capsule().fill(fillColor))
            .overlay(Capsule().strokeBorder(borderColor, lineWidth: 0.75))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private enum SetupStep: Int, CaseIterable, Identifiable {
    case welcome = 0
    case connectVerify = 1
    case paperAndTest = 2
    case shareReady = 3

    var id: Int { rawValue }

    var next: SetupStep {
        SetupStep(rawValue: min(rawValue + 1, SetupStep.shareReady.rawValue)) ?? .shareReady
    }

    var previous: SetupStep {
        SetupStep(rawValue: max(rawValue - 1, SetupStep.welcome.rawValue)) ?? .welcome
    }
}
