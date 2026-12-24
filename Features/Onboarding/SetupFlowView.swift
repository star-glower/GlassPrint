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
    @Environment(\.appLanguage) private var lang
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
                .environment(\.appLanguage, lang)
        }
        .task {
            await appState.autoDetectAndConnectIfAvailable()
            await appState.refreshDiscovery()
        }
    }

    // MARK: - Navigation Chrome (Floating Liquid Glass)

    private var topProgressBar: some View {
        let stepNumber = currentStep.rawValue + 1
        let totalSteps = SetupStep.allCases.count

        return HStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(
                    L10n.pick(
                        en: "Step \(stepNumber) of \(totalSteps)",
                        de: "Schritt \(stepNumber) von \(totalSteps)",
                        ru: "Шаг \(stepNumber) из \(totalSteps)",
                        language: lang
                    )
                )
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

                HStack(spacing: 4) {
                    ForEach(SetupStep.allCases) { step in
                        Capsule()
                            .fill(step == currentStep ? Color.blue : (step.rawValue < currentStep.rawValue ? Color.green.opacity(0.75) : Color.primary.opacity(0.18)))
                            .frame(width: step == currentStep ? 16 : 6, height: 6)
                            .animation(.spring(response: 0.32, dampingFraction: 0.8), value: currentStep)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
            .adaptiveGlassID("setupStepPill", in: setupNamespace)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 4)

            languageMenuButton

            Button {
                HapticEngine.impactLight()
                appState.completeSetup()
            } label: {
                Text(L10n.t(.skip, lang))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .adaptiveGlassEffect(.regular, in: Capsule(), interactive: true)
            .accessibilityLabel(
                L10n.pick(
                    en: "Skip setup flow",
                    de: "Einrichtung überspringen",
                    ru: "Пропустить настройку",
                    language: lang
                )
            )
        }
    }

    private var languageMenuButton: some View {
        Menu {
            ForEach(AppLanguage.allCases) { language in
                Button {
                    HapticEngine.impactLight()
                    appState.setLanguage(language)
                } label: {
                    HStack {
                        Text("\(language.flag) \(language.nativeDisplayName)")
                        if language == lang {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.caption.weight(.semibold))
                Text(lang.shortCode)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.primary)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .contentShape(Capsule())
            .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
        }
        .menuOrder(.fixed)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(L10n.t(.chooseLanguage, lang))
        .accessibilityValue(lang.nativeDisplayName)
    }

    private var bottomNavigationBar: some View {
        HStack(spacing: 12) {
            if currentStep != .welcome {
                Button {
                    HapticEngine.impactLight()
                    goToStep(currentStep.previous)
                } label: {
                    Label(L10n.t(.back, lang), systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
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
                    Label(L10n.t(.startPrinting, lang), systemImage: "printer.fill")
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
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
                        Text(L10n.t(.continueAction, lang))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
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
                eyebrow: L10n.pick(
                    en: "GlassPrint Setup",
                    de: "GlassPrint Einrichtung",
                    ru: "Настройка GlassPrint",
                    language: lang
                ),
                title: L10n.pick(
                    en: "Welcome to GlassPrint",
                    de: "Willkommen bei GlassPrint",
                    ru: "Добро пожаловать в GlassPrint",
                    language: lang
                ),
                subtitle: L10n.pick(
                    en: "Direct native ESC/POS printing for Epson TM-m30 (M335B / 112) with zero proprietary SDKs.",
                    de: "Direkter nativer ESC/POS-Druck für Epson TM-m30 (M335B / 112) ohne proprietäre SDKs.",
                    ru: "Прямая нативная печать ESC/POS для Epson TM-m30 (M335B / 112) без проприетарных SDK.",
                    language: lang
                )
            )

            languageSelectorCard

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

            madeByCreditBadge
        }
    }

    private var languageSelectorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
                Text(L10n.t(.languageTitle, lang))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Text(lang.nativeDisplayName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.blue)
            }

            HStack(spacing: 10) {
                ForEach(AppLanguage.allCases) { language in
                    languageCard(language)
                }
            }

            Text(L10n.t(.languageSubtitle, lang))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(cardStroke)
    }

    private func languageCard(_ language: AppLanguage) -> some View {
        let isSelected = language == lang

        return Button {
            HapticEngine.impactLight()
            appState.setLanguage(language)
        } label: {
            VStack(spacing: 6) {
                Text(language.flag)
                    .font(.title2)
                    .accessibilityHidden(true)

                Text(language.nativeDisplayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                ZStack {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.blue)
                    } else {
                        Text(language.shortCode)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(height: 14)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .background(
                isSelected ? Color.blue.opacity(0.14) : Color.primary.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.blue.opacity(0.70) : Color.primary.opacity(0.10),
                        lineWidth: isSelected ? 1.6 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(language.nativeDisplayName) (\(language.shortCode))")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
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
                    Text(L10n.t(.alreadyConnectedTitle, lang))
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(
                        L10n.pick(
                            en: "Live connection detected and ready to verify or configure.",
                            de: "Live-Verbindung erkannt und bereit zum Prüfen oder Konfigurieren.",
                            ru: "Обнаружено активное подключение — можно проверить или настроить.",
                            language: lang
                        )
                    )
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
                    Text(localizedEndpointSummary(for: endpoint))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(endpoint.transportType.displayName(for: lang))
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

                Text(appState.healthStatus.badge.displayTitle(for: lang))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(severityColor)

                Text("•")
                    .foregroundStyle(.tertiary)

                Text(appState.healthStatus.summaryMessage(for: lang))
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
                    Label(L10n.t(.continueWithConnected, lang), systemImage: "arrow.right.circle.fill")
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
                    Label(L10n.t(.chooseDifferentPrinter, lang), systemImage: "arrow.left.arrow.right")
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
                Text(
                    L10n.pick(
                        en: "Detecting \(endpoint.name)...",
                        de: "Suche \(endpoint.name) ...",
                        ru: "Поиск \(endpoint.name)...",
                        language: lang
                    )
                )
                .font(.headline)
                Text(
                    L10n.pick(
                        en: "Checking \(localizedEndpointSummary(for: endpoint)) and polling DLE EOT status.",
                        de: "Prüfe \(localizedEndpointSummary(for: endpoint)) und frage DLE-EOT-Status ab.",
                        ru: "Проверка \(localizedEndpointSummary(for: endpoint)) и опрос статуса DLE EOT.",
                        language: lang
                    )
                )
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
            Text(
                L10n.pick(
                    en: "Choose How to Connect",
                    de: "Verbindungsart wählen",
                    ru: "Выберите способ подключения",
                    language: lang
                )
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.horizontal, 4)

            transportOptionCard(
                icon: PrinterTransportType.bluetoothMFi.systemImageName,
                accent: .blue,
                title: "\(PrinterTransportType.bluetoothMFi.displayName(for: lang)) (com.epson.escpos)",
                subtitle: L10n.pick(
                    en: "Best for direct iPhone/iPad pairing with your TM-m30.",
                    de: "Ideal für die direkte iPhone-/iPad-Kopplung mit Ihrem TM-m30.",
                    ru: "Лучший вариант для прямого сопряжения iPhone/iPad с TM-m30.",
                    language: lang
                )
            ) {
                HapticEngine.impactLight()
                goToStep(.connectVerify)
            }

            transportOptionCard(
                icon: PrinterTransportType.lanTCP.systemImageName,
                accent: .indigo,
                title: "\(PrinterTransportType.lanTCP.displayName(for: lang)) (TCP 9100)",
                subtitle: L10n.pick(
                    en: "Fast Bonjour discovery, subnet scan, or manual IP entry.",
                    de: "Schnelle Bonjour-Suche, Subnetz-Scan oder manuelle IP-Eingabe.",
                    ru: "Быстрый поиск Bonjour, сканирование подсети или ввод IP вручную.",
                    language: lang
                )
            ) {
                HapticEngine.impactLight()
                goToStep(.connectVerify)
            }

            transportOptionCard(
                icon: PrinterTransportType.simulatorMock.systemImageName,
                accent: .purple,
                title: L10n.pick(
                    en: "Simulator Mock Printer",
                    de: "Simulationsdrucker",
                    ru: "Виртуальный принтер",
                    language: lang
                ),
                subtitle: L10n.pick(
                    en: "Try every template, receipt preview, and status badge without hardware.",
                    de: "Testen Sie alle Vorlagen, Belegvorschauen und Statusanzeigen ohne Hardware.",
                    ru: "Проверьте все шаблоны, предпросмотр чеков и статусы без оборудования.",
                    language: lang
                )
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
            highlightRow(
                icon: "bolt.horizontal.fill",
                color: .blue,
                text: L10n.pick(
                    en: "Raw ESC/POS commands — zero third-party SDK bloat",
                    de: "Reine ESC/POS-Befehle – ohne Drittanbieter-SDK",
                    ru: "Чистые команды ESC/POS — без сторонних SDK",
                    language: lang
                )
            )
            highlightRow(
                icon: "waveform.path.ecg",
                color: .green,
                text: L10n.pick(
                    en: "Live DLE EOT 1..4 cover, paper & cutter monitoring",
                    de: "Live-Überwachung von Deckel, Papier & Cutter (DLE EOT 1..4)",
                    ru: "Мониторинг крышки, бумаги и ножа (DLE EOT 1..4) в реальном времени",
                    language: lang
                )
            )
            highlightRow(
                icon: "square.and.arrow.up",
                color: .indigo,
                text: L10n.pick(
                    en: "Print PDFs & text files directly from the iOS Share Sheet",
                    de: "PDFs & Textdateien direkt über das iOS-Teilen-Menü drucken",
                    ru: "Печать PDF и текстовых файлов прямо из меню «Поделиться» iOS",
                    language: lang
                )
            )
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
                eyebrow: L10n.pick(
                    en: "Connection",
                    de: "Verbindung",
                    ru: "Подключение",
                    language: lang
                ),
                title: L10n.pick(
                    en: "Connect & Verify TM-m30",
                    de: "TM-m30 verbinden & prüfen",
                    ru: "Подключение и проверка TM-m30",
                    language: lang
                ),
                subtitle: L10n.pick(
                    en: "Pick your Bluetooth MFi or LAN printer, run a subnet scan, or check live hardware status.",
                    de: "Wählen Sie Ihren Bluetooth-MFi- oder LAN-Drucker, starten Sie einen Subnetz-Scan oder prüfen Sie den Gerätestatus.",
                    ru: "Выберите Bluetooth MFi или сетевой принтер, просканируйте подсеть или проверьте статус.",
                    language: lang
                )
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

                Text(
                    L10n.pick(
                        en: "DLE EOT 1..4 Health",
                        de: "DLE EOT 1..4 Status",
                        ru: "Состояние DLE EOT 1..4",
                        language: lang
                    )
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

                Spacer()

                Text(appState.healthStatus.badge.displayTitle(for: lang))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(color.opacity(0.12), in: Capsule())
            }

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        appState.activeEndpoint?.name ?? L10n.pick(
                            en: "No printer selected",
                            de: "Kein Drucker ausgewählt",
                            ru: "Принтер не выбран",
                            language: lang
                        )
                    )
                    .font(.subheadline.weight(.semibold))
                    Text(appState.healthStatus.summaryMessage(for: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    HapticEngine.impactLight()
                    showLocalTroubleshooter = true
                } label: {
                    Label(
                        L10n.pick(
                            en: "Open Troubleshooter",
                            de: "Diagnose öffnen",
                            ru: "Открыть диагностику",
                            language: lang
                        ),
                        systemImage: "wrench.and.screwdriver"
                    )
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
                Label(
                    "\(PrinterTransportType.bluetoothMFi.displayName(for: lang)) (com.epson.escpos)",
                    systemImage: PrinterTransportType.bluetoothMFi.systemImageName
                )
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
                .accessibilityLabel(
                    L10n.pick(
                        en: "Refresh Bluetooth printers",
                        de: "Bluetooth-Drucker aktualisieren",
                        ru: "Обновить список Bluetooth-принтеров",
                        language: lang
                    )
                )
            }

            if appState.discoveredBluetoothPrinters.isEmpty {
                Text(
                    L10n.pick(
                        en: "No paired TM-m30 accessories currently connected.",
                        de: "Derzeit ist kein gekoppelter TM-m30 verbunden.",
                        ru: "Нет подключённых сопряжённых принтеров TM-m30.",
                        language: lang
                    )
                )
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
                    Text(
                        L10n.pick(
                            en: "Pair Bluetooth Printer",
                            de: "Bluetooth-Drucker koppeln",
                            ru: "Подключить Bluetooth-принтер",
                            language: lang
                        )
                    )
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

            Text(
                L10n.pick(
                    en: "iOS pairing: Settings > Bluetooth > TM-m30. Confirm the printer is in MFi Bluetooth mode.",
                    de: "iOS-Kopplung: Einstellungen > Bluetooth > TM-m30. Prüfen Sie, ob der MFi-Bluetooth-Modus aktiv ist.",
                    ru: "Сопряжение в iOS: Настройки > Bluetooth > TM-m30. Убедитесь, что включён режим Bluetooth MFi.",
                    language: lang
                )
            )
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
                Label(
                    "\(PrinterTransportType.lanTCP.displayName(for: lang)) (TCP 9100)",
                    systemImage: PrinterTransportType.lanTCP.systemImageName
                )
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
                        Text(
                            L10n.pick(
                                en: "Scanning Wi-Fi Subnet...",
                                de: "Scanne WLAN-Subnetz ...",
                                ru: "Сканирование подсети Wi-Fi...",
                                language: lang
                            )
                        )
                    } else {
                        Image(systemName: "dot.radiowaves.left.and.right")
                        Text(
                            L10n.pick(
                                en: "Scan Wi-Fi Subnet",
                                de: "WLAN-Subnetz scannen",
                                ru: "Сканировать подсеть Wi-Fi",
                                language: lang
                            )
                        )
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
                Text(
                    L10n.pick(
                        en: "No Bonjour LAN printers found yet. Scan your subnet or enter an IP address below.",
                        de: "Noch keine Bonjour-LAN-Drucker gefunden. Scannen Sie Ihr Subnetz oder geben Sie unten eine IP-Adresse ein.",
                        ru: "Принтеры LAN по Bonjour пока не найдены. Просканируйте подсеть или введите IP-адрес ниже.",
                        language: lang
                    )
                )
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
                Text(
                    L10n.pick(
                        en: "Manual IP:9100 Connect",
                        de: "Manuelle IP:9100-Verbindung",
                        ru: "Ручное подключение IP:9100",
                        language: lang
                    )
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

                TextField(
                    L10n.pick(
                        en: "Printer Name (optional)",
                        de: "Druckername (optional)",
                        ru: "Имя принтера (необязательно)",
                        language: lang
                    ),
                    text: $manualName
                )
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()

                HStack(spacing: 8) {
                    TextField("192.168.1.50", text: $manualHost)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel(
                            L10n.pick(
                                en: "IP address or hostname",
                                de: "IP-Adresse oder Hostname",
                                ru: "IP-адрес или имя хоста",
                                language: lang
                            )
                        )

                    TextField("9100", text: $manualPortText)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(width: 78)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "TCP port",
                                de: "TCP-Port",
                                ru: "Порт TCP",
                                language: lang
                            )
                        )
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
                        Text(
                            L10n.pick(
                                en: "Connect & Save IP",
                                de: "Verbinden & IP speichern",
                                ru: "Подключить и сохранить IP",
                                language: lang
                            )
                        )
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
        let title = L10n.pick(
            en: "Simulator Mock Printer",
            de: "Simulationsdrucker",
            ru: "Виртуальный принтер",
            language: lang
        )

        return HStack(spacing: 12) {
            Image(systemName: PrinterTransportType.simulatorMock.systemImageName)
                .font(.title3)
                .foregroundStyle(appState.settings.useSimulatorMock ? .blue : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(
                    L10n.pick(
                        en: "Virtual TM-m30 for testing receipts and status states without hardware.",
                        de: "Virtueller TM-m30 zum Testen von Belegen und Statusmeldungen ohne Hardware.",
                        ru: "Виртуальный TM-m30 для проверки чеков и статусов без оборудования.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle(title, isOn: mockToggleBinding)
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
                    Text(localizedEndpointSummary(for: printer))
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
                    Text(
                        L10n.pick(
                            en: "Connect",
                            de: "Verbinden",
                            ru: "Подключить",
                            language: lang
                        )
                    )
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
        .accessibilityAddTraits(isConnected ? [.isSelected] : [])
        .accessibilityValue(
            isConnected
                ? L10n.t(.statusOnline, lang)
                : (isConnecting ? L10n.t(.connecting, lang) : "")
        )
    }

    // MARK: - Step 3: Paper Width, Cutter & Test Receipt

    private func paperAndTestStep(settings: Binding<PrinterSettings>) -> some View {
        let cutModeLabel = L10n.pick(
            en: "Cut Mode",
            de: "Schnittmodus",
            ru: "Режим отреза",
            language: lang
        )
        let ditheringLabel = L10n.pick(
            en: "Default Dithering",
            de: "Standard-Dithering",
            ru: "Дизеринг по умолчанию",
            language: lang
        )

        return VStack(alignment: .leading, spacing: 16) {
            stepHeader(
                eyebrow: L10n.pick(
                    en: "Calibration",
                    de: "Kalibrierung",
                    ru: "Калибровка",
                    language: lang
                ),
                title: L10n.pick(
                    en: "Paper Width, Cutter & Test",
                    de: "Papierbreite, Cutter & Test",
                    ru: "Ширина бумаги, отрезчик и тест",
                    language: lang
                ),
                subtitle: L10n.pick(
                    en: "Match the roll installed inside your TM-m30 and print a quick verification slip.",
                    de: "Passen Sie die Breite an die eingelegte Rolle im TM-m30 an und drucken Sie einen kurzen Testbon.",
                    ru: "Выберите ширину установленного рулона TM-m30 и распечатайте проверочный чек.",
                    language: lang
                )
            )

            VStack(alignment: .leading, spacing: 12) {
                Text(
                    L10n.pick(
                        en: "Paper Roll Width",
                        de: "Papierrollenbreite",
                        ru: "Ширина рулона бумаги",
                        language: lang
                    )
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

                HStack(spacing: 12) {
                    paperWidthCard(
                        width: .mm80,
                        subtitle: L10n.pick(
                            en: "576 dots • 48 cols",
                            de: "576 Punkte • 48 Z.",
                            ru: "576 точек • 48 симв.",
                            language: lang
                        ),
                        visualFraction: 1.0,
                        isSelected: settings.wrappedValue.paperWidth == .mm80
                    ) {
                        HapticEngine.impactLight()
                        settings.wrappedValue.paperWidth = .mm80
                    }

                    paperWidthCard(
                        width: .mm58,
                        subtitle: L10n.pick(
                            en: "420 dots • 35 cols",
                            de: "420 Punkte • 35 Z.",
                            ru: "420 точек • 35 симв.",
                            language: lang
                        ),
                        visualFraction: 0.72,
                        isSelected: settings.wrappedValue.paperWidth == .mm58
                    ) {
                        HapticEngine.impactLight()
                        settings.wrappedValue.paperWidth = .mm58
                    }
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                Toggle(
                    L10n.pick(
                        en: "Auto-Cut After Printing",
                        de: "Automatisch schneiden",
                        ru: "Автоотрез после печати",
                        language: lang
                    ),
                    isOn: settings.autoCut
                )
                .font(.subheadline.weight(.medium))
                .tint(.blue)

                VStack(alignment: .leading, spacing: 6) {
                    Text(cutModeLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Picker(cutModeLabel, selection: settings.cutMode) {
                        ForEach(CutMode.allCases) { mode in
                            Text(mode.displayName(for: lang)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!settings.wrappedValue.autoCut)
                }

                Stepper(value: extraFeedLinesBinding(settings: settings), in: 0...10) {
                    HStack {
                        Text(
                            L10n.pick(
                                en: "Extra Feed Lines",
                                de: "Zusätzliche Vorschubzeilen",
                                ru: "Доп. строки прокрутки",
                                language: lang
                            )
                        )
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
                        Text(ditheringLabel)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Picker(ditheringLabel, selection: settings.defaultDithering) {
                            ForEach(DitheringAlgorithm.allCases) { algorithm in
                                Text(algorithm.displayName(for: lang)).tag(algorithm)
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
                            Text(
                                L10n.pick(
                                    en: "Printing Test Receipt...",
                                    de: "Testbeleg wird gedruckt ...",
                                    ru: "Печать тестового чека...",
                                    language: lang
                                )
                            )
                        } else {
                            Image(systemName: "doc.text.magnifyingglass")
                            Text(
                                L10n.pick(
                                    en: "Print Test Receipt",
                                    de: "Testbeleg drucken",
                                    ru: "Напечатать тестовый чек",
                                    language: lang
                                )
                            )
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
                    Text(
                        L10n.pick(
                            en: "Prints alignment borders, Font A/B samples, and your active TM-m30 endpoint details.",
                            de: "Druckt Ausrichtungsrahmen, Font-A/B-Muster und Details zur aktiven TM-m30-Verbindung.",
                            ru: "Печатает рамку выравнивания, образцы Font A/B и данные активного подключения TM-m30.",
                            language: lang
                        )
                    )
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
                        Text(
                            L10n.pick(
                                en: "\(width.millimeterWidth)mm",
                                de: "\(width.millimeterWidth) mm",
                                ru: "\(width.millimeterWidth) мм",
                                language: lang
                            )
                        )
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
        .accessibilityLabel(width.displayName(for: lang))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - Step 4: Share Sheet Menu Setup & Ready

    private var shareReadyStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            stepHeader(
                eyebrow: L10n.pick(
                    en: "Share Sheet",
                    de: "Teilen-Menü",
                    ru: "Меню «Поделиться»",
                    language: lang
                ),
                title: L10n.pick(
                    en: "Print PDFs & Text Anywhere",
                    de: "PDFs & Texte überall drucken",
                    ru: "Печатайте PDF и текст откуда угодно",
                    language: lang
                ),
                subtitle: L10n.pick(
                    en: "Send PDFs and .txt / .md / .rtf files straight to your TM-m30 from the iOS Share Sheet menu.",
                    de: "Senden Sie PDFs sowie .txt-, .md- und .rtf-Dateien direkt aus dem iOS-Teilen-Menü an Ihren TM-m30.",
                    ru: "Отправляйте PDF, .txt, .md и .rtf прямо на TM-m30 из меню «Поделиться» iOS.",
                    language: lang
                )
            )

            // Stylized Share Sheet action mockup
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    appBadge(
                        icon: "folder.fill",
                        title: L10n.pick(en: "Files", de: "Dateien", ru: "Файлы", language: lang),
                        color: .blue
                    )
                    appBadge(icon: "safari.fill", title: "Safari", color: .cyan)
                    appBadge(
                        icon: "envelope.fill",
                        title: L10n.pick(en: "Mail", de: "Mail", ru: "Почта", language: lang),
                        color: .indigo
                    )
                    appBadge(
                        icon: "note.text",
                        title: L10n.pick(en: "Notes", de: "Notizen", ru: "Заметки", language: lang),
                        color: .orange
                    )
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
                        Text(
                            L10n.pick(
                                en: "Print with GlassPrint",
                                de: "Mit GlassPrint drucken",
                                ru: "Печать через GlassPrint",
                                language: lang
                            )
                        )
                        .font(.subheadline.weight(.semibold))
                        Text(
                            L10n.pick(
                                en: "PDF, .txt, .md, and .rtf files • Auto-detects TM-m30",
                                de: "PDF-, .txt-, .md- und .rtf-Dateien • Erkennt TM-m30 automatisch",
                                ru: "Файлы PDF, .txt, .md и .rtf • Автопоиск TM-m30",
                                language: lang
                            )
                        )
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
                Label(
                    L10n.pick(
                        en: "Pin to Share Sheet Favorites",
                        de: "Zu Teilen-Favoriten hinzufügen",
                        ru: "Закрепить в избранном",
                        language: lang
                    ),
                    systemImage: "pin.fill"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.blue)

                instructionStep(
                    number: 1,
                    text: L10n.pick(
                        en: "Open any PDF, .txt, .md, or .rtf file in Files, Safari, Mail, or Notes.",
                        de: "Öffnen Sie eine PDF-, .txt-, .md- oder .rtf-Datei in Dateien, Safari, Mail oder Notizen.",
                        ru: "Откройте любой файл PDF, .txt, .md или .rtf в «Файлах», Safari, «Почте» или «Заметках».",
                        language: lang
                    )
                )
                instructionStep(
                    number: 2,
                    text: L10n.pick(
                        en: "Tap Share, then scroll down to the actions list.",
                        de: "Tippen Sie auf Teilen und scrollen Sie zur Aktionsliste.",
                        ru: "Нажмите «Поделиться» и прокрутите список до действий.",
                        language: lang
                    )
                )
                instructionStep(
                    number: 3,
                    text: L10n.pick(
                        en: "Tap Edit Actions, then tap + Print with GlassPrint to pin it to your Favorites.",
                        de: "Tippen Sie auf Aktionen bearbeiten und dann auf + Mit GlassPrint drucken, um es zu den Favoriten hinzuzufügen.",
                        ru: "Нажмите «Править действия…», затем + «Печать через GlassPrint», чтобы закрепить в избранном.",
                        language: lang
                    )
                )
            }
            .padding(16)
            .background(cardBackground(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(cardStroke)

            // Readiness summary
            readinessSummaryCard

            madeByCreditBadge
        }
    }

    private var madeByCreditBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.fill")
                .font(.caption2)
                .foregroundStyle(.blue.opacity(0.8))
            Text(
                L10n.pick(
                    en: "Made by | StarGlower",
                    de: "Erstellt von | StarGlower",
                    ru: "Создано | StarGlower",
                    language: lang
                )
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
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
        let cutSummary = appState.settings.autoCut
            ? appState.settings.cutMode.displayName(for: lang)
            : L10n.pick(en: "No Auto-Cut", de: "Kein Auto-Schnitt", ru: "Без автоотреза", language: lang)

        return HStack(spacing: 12) {
            Image(systemName: appState.activeEndpoint?.transportType.systemImageName ?? "printer.dotmatrix")
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(
                    appState.activeEndpoint?.name ?? L10n.pick(
                        en: "Ready to Print",
                        de: "Druckbereit",
                        ru: "Готов к печати",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))
                Text("\(appState.settings.paperWidth.displayName(for: lang)) • \(cutSummary) • \(appState.settings.defaultDithering.displayName(for: lang))")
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
        bluetoothErrorMessage = L10n.pick(
            en: "Bluetooth MFi accessory pairing is only available on iOS devices.",
            de: "Die Bluetooth-MFi-Kopplung ist nur auf iOS-Geräten verfügbar.",
            ru: "Сопряжение аксессуаров Bluetooth MFi доступно только на iOS.",
            language: lang
        )
        #endif
    }

    private func submitManualPrinter() {
        let trimmedHost = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPort = manualPortText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = manualName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedHost.isEmpty else {
            manualValidationError = L10n.pick(
                en: "Enter an IP address or hostname.",
                de: "Bitte geben Sie eine IP-Adresse oder einen Hostnamen ein.",
                ru: "Введите IP-адрес или имя хоста.",
                language: lang
            )
            HapticEngine.warning()
            return
        }

        let portString = trimmedPort.isEmpty ? "9100" : trimmedPort
        guard let parsedPort = UInt16(portString), parsedPort > 0 else {
            manualValidationError = L10n.pick(
                en: "Port must be between 1 and 65535.",
                de: "Der Port muss zwischen 1 und 65535 liegen.",
                ru: "Порт должен быть от 1 до 65535.",
                language: lang
            )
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

    private func localizedEndpointSummary(for endpoint: PrinterEndpoint) -> String {
        switch endpoint.transportType {
        case .simulatorMock:
            return L10n.pick(
                en: "In-App Simulator",
                de: "App-Simulator",
                ru: "Встроенный симулятор",
                language: lang
            )
        case .lanTCP, .bluetoothMFi:
            return endpoint.endpointSummary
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
            return L10n.pick(
                en: "Crisp high-contrast detail ideal for thermal receipts and photos.",
                de: "Scharfe, kontrastreiche Details – ideal für Thermobelege und Fotos.",
                ru: "Чёткие контрастные детали — идеально для термочеков и фото.",
                language: lang
            )
        case .floydSteinberg:
            return L10n.pick(
                en: "Smooth tonal gradients across mid-tones.",
                de: "Gleichmäßige Tonwertübergänge in den Mitteltönen.",
                ru: "Плавные градации оттенков в средних тонах.",
                language: lang
            )
        case .bayer4x4:
            return L10n.pick(
                en: "Ordered retro halftone grid ideal for stylized art and shading.",
                de: "Geordnetes Retro-Halbtonraster für Grafiken und Schattierungen.",
                ru: "Регулярный ретро-растр для графики и стилизации.",
                language: lang
            )
        case .sierraLite:
            return L10n.pick(
                en: "Fast, clean error diffusion balancing detail and contrast.",
                de: "Schnelle, saubere Fehlerdiffusion mit ausgewogenem Kontrast.",
                ru: "Быстрое сглаживание с балансом детализации и контраста.",
                language: lang
            )
        case .threshold:
            return L10n.pick(
                en: "Sharp black-and-white output ideal for PDFs, logos, and text.",
                de: "Glasklares Schwarz-Weiß – ideal für PDFs, Logos und Text.",
                ru: "Резкий чёрно-белый вывод — идеально для PDF, логотипов и текста.",
                language: lang
            )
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
