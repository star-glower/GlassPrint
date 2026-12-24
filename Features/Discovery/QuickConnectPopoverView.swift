import SwiftUI

/// Floating Liquid Glass popover that morphs open from `GlassStatusPill`
/// inside the outer `AdaptiveGlassContainer`.
public struct QuickConnectPopoverView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    private let namespace: Namespace.ID

    public init(namespace: Namespace.ID) {
        self.namespace = namespace
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerRow
            statusBanner
            Divider()
                .overlay(Color.primary.opacity(0.10))
            quickSwitchSection
            actionButtonsGrid
        }
        .padding(18)
        .frame(maxWidth: 380)
        .adaptiveGlassEffect(
            .regular,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous),
            interactive: false
        )
        .adaptiveGlassID("printerStatusPill", in: namespace)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            L10n.pick(
                en: "Quick Connect Printer Popover",
                de: "Drucker-Schnellverbindung",
                ru: "Быстрое подключение принтера",
                language: lang
            )
        )
    }

    // MARK: - Subviews

    private var headerRow: some View {
        HStack(spacing: 12) {
            transportIconBadge

            VStack(alignment: .leading, spacing: 2) {
                Text(displayPrinterName)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(displayPrinterSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                HapticEngine.impactLight()
                closePopover()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .background(Color.primary.opacity(0.08), in: Circle())
            .foregroundStyle(.secondary)
            .accessibilityLabel(
                L10n.pick(
                    en: "Close Quick Connect",
                    de: "Schnellverbindung schließen",
                    ru: "Закрыть быстрое подключение",
                    language: lang
                )
            )
        }
    }

    private var transportIconBadge: some View {
        let iconName = displayEndpoint?.transportType.systemImageName ?? "printer.dotmatrix"
        let tint = severityColor(appState.healthStatus.badge.severity)

        return ZStack {
            Circle()
                .fill(tint.opacity(0.16))
                .frame(width: 40, height: 40)

            if isConnecting {
                ProgressView()
                    .controlSize(.small)
                    .tint(tint)
            } else {
                Image(systemName: iconName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
            }
        }
        .accessibilityHidden(true)
    }

    private var statusBanner: some View {
        let badge = appState.healthStatus.badge
        let color = severityColor(badge.severity)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)

                Text(badge.displayTitle(for: lang))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)

                Spacer()

                if let endpoint = displayEndpoint {
                    Text(endpoint.transportType.displayName(for: lang))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }

            Text(statusMessage)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(color.opacity(0.20), lineWidth: 1)
        )
    }

    private var quickSwitchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(
                L10n.pick(
                    en: "Quick Switch",
                    de: "Schnellwechsel",
                    ru: "Быстрый выбор",
                    language: lang
                )
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)

            // Simulator Mock toggle row (plain surface, no nested glass)
            HStack(spacing: 10) {
                Image(systemName: PrinterTransportType.simulatorMock.systemImageName)
                    .font(.subheadline)
                    .foregroundStyle(appState.settings.useSimulatorMock ? .blue : .secondary)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(
                        L10n.pick(
                            en: "Simulator Mock Printer",
                            de: "Simulator-Testdrucker",
                            ru: "Виртуальный принтер",
                            language: lang
                        )
                    )
                    .font(.subheadline.weight(.medium))

                    Text(
                        L10n.pick(
                            en: "State: \(appState.simulatedBadge.displayTitle(for: lang))",
                            de: "Status: \(appState.simulatedBadge.displayTitle(for: lang))",
                            ru: "Статус: \(appState.simulatedBadge.displayTitle(for: lang))",
                            language: lang
                        )
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle(
                    L10n.pick(
                        en: "Simulator Mock Printer",
                        de: "Simulator-Testdrucker",
                        ru: "Виртуальный принтер",
                        language: lang
                    ),
                    isOn: mockToggleBinding
                )
                .labelsHidden()
                .tint(.blue)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            if appState.savedFavorites.isEmpty {
                Text(
                    L10n.pick(
                        en: "Star printers in All Printers for one-tap switching.",
                        de: "Markiere Drucker unter „Alle Drucker“ mit einem Stern für schnellen Wechsel.",
                        ru: "Отметьте принтеры звёздочкой в «Все принтеры» для быстрого переключения.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
            } else {
                VStack(spacing: 6) {
                    ForEach(appState.savedFavorites.prefix(4)) { printer in
                        favoriteRow(printer)
                    }
                }
            }
        }
    }

    private func favoriteRow(_ printer: PrinterEndpoint) -> some View {
        let isActive = appState.activeEndpoint?.id == printer.id && isConnected

        return Button {
            HapticEngine.impactLight()
            Task {
                await appState.connect(to: printer)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: printer.transportType.systemImageName)
                    .font(.subheadline)
                    .foregroundStyle(isActive ? .blue : .secondary)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(printer.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(endpointDetail(printer))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if isActive {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                (isActive ? Color.blue.opacity(0.14) : Color.primary.opacity(0.05)),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            L10n.pick(
                en: "Connect to \(printer.name)",
                de: "Mit \(printer.name) verbinden",
                ru: "Подключиться к \(printer.name)",
                language: lang
            )
        )
    }

    private var actionButtonsGrid: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    HapticEngine.impactLight()
                    openSheetAfterClosing {
                        appState.showPrintersSheet = true
                    }
                } label: {
                    Label(L10n.t(.allPrinters, lang), systemImage: "list.bullet.rectangle")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(PopoverCapsuleButtonStyle(prominent: false))

                Button {
                    HapticEngine.impactLight()
                    openSheetAfterClosing {
                        appState.showTroubleshooterSheet = true
                    }
                } label: {
                    Label(L10n.t(.troubleshoot, lang), systemImage: "wrench.and.screwdriver")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(PopoverCapsuleButtonStyle(prominent: false))
            }

            HStack(spacing: 8) {
                Button {
                    HapticEngine.impactLight()
                    openSheetAfterClosing {
                        appState.showSettingsSheet = true
                    }
                } label: {
                    Label(L10n.t(.settings, lang), systemImage: "gearshape")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(PopoverCapsuleButtonStyle(prominent: false))

                Button {
                    HapticEngine.impactLight()
                    openSheetAfterClosing {
                        appState.openSetupFlow()
                    }
                } label: {
                    Label(L10n.t(.setupFlow, lang), systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(PopoverCapsuleButtonStyle(prominent: false))
            }

            Button {
                HapticEngine.impactMedium()
                handleConnectionToggle()
            } label: {
                Label(
                    isConnectedOrConnecting
                        ? L10n.pick(en: "Disconnect", de: "Trennen", ru: "Отключить", language: lang)
                        : L10n.pick(en: "Reconnect", de: "Neu verbinden", ru: "Переподключить", language: lang),
                    systemImage: isConnectedOrConnecting ? "xmark.circle" : "arrow.clockwise"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .padding(.horizontal, 12)
            }
            .buttonStyle(
                PopoverCapsuleButtonStyle(
                    prominent: !isConnectedOrConnecting,
                    tint: isConnectedOrConnecting ? .red : .blue
                )
            )
        }
    }

    // MARK: - Helpers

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

    private var displayEndpoint: PrinterEndpoint? {
        switch appState.connectionState {
        case .connected(let endpoint), .connecting(let endpoint):
            return endpoint
        case .disconnected, .failed:
            return appState.activeEndpoint
        }
    }

    private var isConnected: Bool {
        if case .connected = appState.connectionState {
            return true
        }
        return false
    }

    private var isConnecting: Bool {
        if case .connecting = appState.connectionState {
            return true
        }
        return false
    }

    private var isConnectedOrConnecting: Bool {
        isConnected || isConnecting
    }

    private var displayPrinterName: String {
        displayEndpoint?.name ?? L10n.t(.notConnected, lang)
    }

    private var displayPrinterSubtitle: String {
        guard let endpoint = displayEndpoint else {
            return L10n.pick(
                en: "Select a TM-m30 or enable Simulator Mock",
                de: "TM-m30 wählen oder Simulator-Testdrucker aktivieren",
                ru: "Выберите TM-m30 или включите виртуальный принтер",
                language: lang
            )
        }
        return endpointDetail(endpoint)
    }

    private var statusMessage: String {
        switch appState.connectionState {
        case .connecting(let endpoint):
            return L10n.pick(
                en: "Connecting to \(endpoint.name)...",
                de: "Verbinde mit \(endpoint.name)…",
                ru: "Подключение к \(endpoint.name)…",
                language: lang
            )
        case .failed(let message):
            return message
        case .connected, .disconnected:
            return appState.healthStatus.summaryMessage(for: lang)
        }
    }

    private func endpointDetail(_ endpoint: PrinterEndpoint) -> String {
        switch endpoint.transportType {
        case .lanTCP:
            let host = endpoint.host ?? L10n.pick(
                en: "Unknown host",
                de: "Unbekannter Host",
                ru: "Неизвестный хост",
                language: lang
            )
            let port = endpoint.port ?? 9100
            return "\(endpoint.modelName) • \(host):\(port)"
        case .bluetoothMFi:
            if let serial = endpoint.serialNumber, !serial.isEmpty {
                return "\(endpoint.modelName) • BT \(serial)"
            }
            return "\(endpoint.modelName) • \(endpoint.transportType.displayName(for: lang))"
        case .simulatorMock:
            return L10n.pick(
                en: "Virtual Epson TM-m30 (M335B)",
                de: "Virtueller Epson TM-m30 (M335B)",
                ru: "Виртуальный Epson TM-m30 (M335B)",
                language: lang
            )
        }
    }

    private func severityColor(_ severity: HealthSeverity) -> Color {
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

    private func closePopover() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            appState.showQuickConnectPopover = false
        }
    }

    private func openSheetAfterClosing(_ action: @escaping @MainActor () -> Void) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            appState.showQuickConnectPopover = false
        }
        action()
    }

    private func handleConnectionToggle() {
        if isConnectedOrConnecting {
            Task {
                await appState.disconnect()
            }
            return
        }

        if let target = appState.activeEndpoint
            ?? appState.savedFavorites.first
            ?? (appState.settings.useSimulatorMock ? .simulatorMock : nil)
        {
            Task {
                await appState.connect(to: target)
            }
        } else {
            openSheetAfterClosing {
                appState.showPrintersSheet = true
            }
        }
    }
}

private struct PopoverCapsuleButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var tint: Color = .blue

    func makeBody(configuration: Configuration) -> some View {
        let isDestructive = !prominent && tint == .red
        let foreground: Color = prominent ? .white : (isDestructive ? .red : .primary)
        let fillColor: Color = prominent
            ? tint.opacity(configuration.isPressed ? 0.78 : 0.94)
            : (isDestructive ? Color.red : Color.primary).opacity(configuration.isPressed ? 0.20 : 0.10)
        let borderColor: Color = prominent
            ? Color.white.opacity(0.24)
            : (isDestructive ? Color.red.opacity(0.28) : Color.primary.opacity(0.14))

        return configuration.label
            .foregroundStyle(foreground)
            .background(Capsule().fill(fillColor))
            .overlay(Capsule().strokeBorder(borderColor, lineWidth: 0.75))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
