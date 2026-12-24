import SwiftUI
#if canImport(ExternalAccessory)
import ExternalAccessory
#endif

/// Native discovery sheet for LAN TCP 9100, Bluetooth MFi (`com.epson.escpos`),
/// manual IP entry, saved favorites, and Simulator Mock Printer simulation.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `List` rows.
public struct PrintersDiscoverySheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    @State private var manualName: String = ""
    @State private var manualHost: String = ""
    @State private var manualPortText: String = "9100"
    @State private var manualValidationError: String?
    @State private var isSubmittingManual: Bool = false

    @State private var bluetoothErrorMessage: String?
    @State private var isOpeningBluetoothPicker: Bool = false

    private let simulatedBadgeOptions: [PrinterHealthBadge] = [
        .online,
        .paperNearEnd,
        .paperOut,
        .coverOpen,
        .error,
        .offline
    ]

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                if let bannerMessage = activeErrorMessage {
                    errorBannerSection(bannerMessage)
                }

                simulatorMockSection
                lanDiscoverySection
                bluetoothMFiSection
                manualEntrySection
                savedFavoritesSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle(
                L10n.pick(en: "Printers", de: "Drucker", ru: "Принтеры", language: lang)
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t(.done, lang)) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        HapticEngine.impactLight()
                        appState.showPrintersSheet = false
                        dismiss()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            appState.showTroubleshooterSheet = true
                        }
                    } label: {
                        Label(L10n.t(.troubleshoot, lang), systemImage: "wrench.and.screwdriver")
                    }
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Troubleshoot Connection",
                            de: "Verbindung prüfen",
                            ru: "Диагностика подключения",
                            language: lang
                        )
                    )
                }
            }
            .refreshable {
                await appState.refreshDiscovery()
            }
            .task {
                await appState.refreshDiscovery()
            }
        }
    }

    // MARK: - Sections

    private func errorBannerSection(_ message: String) -> some View {
        Section {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .padding(.top, 2)

                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.primary)

                Spacer()

                Button {
                    bluetoothErrorMessage = nil
                    appState.lastErrorMessage = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(
                    L10n.pick(
                        en: "Dismiss Error",
                        de: "Fehler schließen",
                        ru: "Скрыть ошибку",
                        language: lang
                    )
                )
            }
            .padding(.vertical, 2)
        }
    }

    private var simulatorMockSection: some View {
        Section {
            Toggle(isOn: mockToggleBinding) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            L10n.pick(
                                en: "Use Simulator Mock Printer",
                                de: "Simulator-Testdrucker verwenden",
                                ru: "Использовать виртуальный принтер",
                                language: lang
                            )
                        )
                        .font(.body.weight(.medium))

                        Text(
                            L10n.pick(
                                en: "Virtual Epson TM-m30 for testing every screen without hardware",
                                de: "Virtueller Epson TM-m30 zum Testen aller Ansichten ohne Hardware",
                                ru: "Виртуальный Epson TM-m30 для проверки всех экранов без принтера",
                                language: lang
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: PrinterTransportType.simulatorMock.systemImageName)
                        .foregroundStyle(.blue)
                }
            }
            .tint(.blue)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(
                        L10n.pick(
                            en: "Simulate Health State",
                            de: "Status simulieren",
                            ru: "Имитация состояния",
                            language: lang
                        )
                    )
                    .font(.subheadline.weight(.medium))
                    Spacer()
                    statusPillLabel(for: appState.simulatedBadge)
                }

                Picker(
                    L10n.pick(
                        en: "Simulated Printer Health",
                        de: "Simulierter Druckerstatus",
                        ru: "Имитация состояния принтера",
                        language: lang
                    ),
                    selection: simulatedBadgeBinding
                ) {
                    ForEach(simulatedBadgeOptions) { badge in
                        Text(shortSegmentTitle(for: badge))
                            .tag(badge)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel(
                    L10n.pick(
                        en: "Simulated printer health state",
                        de: "Simulierter Druckerstatus",
                        ru: "Имитация состояния принтера",
                        language: lang
                    )
                )

                Text(appState.healthStatus.summaryMessage(for: lang))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } header: {
            Text(
                L10n.pick(
                    en: "Simulator Mock Printer",
                    de: "Simulator-Testdrucker",
                    ru: "Виртуальный принтер",
                    language: lang
                )
            )
        } footer: {
            Text(
                L10n.pick(
                    en: "Test Online, Paper Near End, Paper Out, Cover Open, Error, and Offline UI states directly in Xcode Simulator.",
                    de: "Teste Online, Papier knapp, Papier leer, Deckel offen, Fehler und Offline direkt im Simulator.",
                    ru: "Проверяйте состояния «Онлайн», «Мало бумаги», «Нет бумаги», «Открыта крышка», «Ошибка» и «Офлайн» прямо в симуляторе.",
                    language: lang
                )
            )
        }
    }

    private var lanDiscoverySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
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
                                    de: "WLAN-Subnetz wird durchsucht…",
                                    ru: "Сканирование подсети Wi-Fi…",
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
                    .contentShape(Rectangle())
                }
                .disabled(appState.isScanningSubnet)

                if appState.isScanningSubnet {
                    ProgressView(value: min(max(appState.subnetScanProgress, 0), 1))
                        .progressViewStyle(.linear)
                        .tint(.blue)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Subnet scan progress",
                                de: "Fortschritt des Subnetz-Scans",
                                ru: "Прогресс сканирования подсети",
                                language: lang
                            )
                        )
                }
            }
            .padding(.vertical, 2)

            if appState.discoveredLANPrinters.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "wifi")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            L10n.pick(
                                en: "No LAN printers discovered yet",
                                de: "Noch keine LAN-Drucker gefunden",
                                ru: "Сетевые принтеры пока не найдены",
                                language: lang
                            )
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                        Text(
                            L10n.pick(
                                en: "Pull to refresh Bonjour or run Scan Wi-Fi Subnet.",
                                de: "Zum Aktualisieren ziehen oder WLAN-Subnetz scannen.",
                                ru: "Потяните вниз для обновления Bonjour или просканируйте подсеть.",
                                language: lang
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 4)
            } else {
                ForEach(appState.discoveredLANPrinters) { printer in
                    printerRow(printer)
                }
            }
        } header: {
            Text(
                L10n.pick(
                    en: "Discovered LAN Printers (TCP 9100)",
                    de: "Gefundene LAN-Drucker (TCP 9100)",
                    ru: "Найденные LAN-принтеры (TCP 9100)",
                    language: lang
                )
            )
        } footer: {
            Text(
                L10n.pick(
                    en: "Searches Bonjour (_pdl-datastream._tcp, _printer._tcp, _http._tcp) and probes raw TCP port 9100 across your local Wi-Fi subnet.",
                    de: "Durchsucht Bonjour (_pdl-datastream._tcp, _printer._tcp, _http._tcp) und prüft TCP-Port 9100 im lokalen WLAN-Subnetz.",
                    ru: "Ищет через Bonjour (_pdl-datastream._tcp, _printer._tcp, _http._tcp) и проверяет порт TCP 9100 в локальной сети Wi-Fi.",
                    language: lang
                )
            )
        }
    }

    private var bluetoothMFiSection: some View {
        Section {
            if appState.discoveredBluetoothPrinters.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: PrinterTransportType.bluetoothMFi.systemImageName)
                        .foregroundStyle(.secondary)
                    Text(
                        L10n.pick(
                            en: "No paired TM-m30 accessories currently connected.",
                            de: "Derzeit ist kein gekoppelter TM-m30 verbunden.",
                            ru: "Нет подключённых сопряжённых принтеров TM-m30.",
                            language: lang
                        )
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(appState.discoveredBluetoothPrinters) { printer in
                    printerRow(printer)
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
                        Image(systemName: "magnifyingglass")
                    }
                    Text(
                        L10n.pick(
                            en: "Pair Bluetooth MFi Accessory",
                            de: "Bluetooth-MFi-Zubehör koppeln",
                            ru: "Подключить Bluetooth MFi",
                            language: lang
                        )
                    )
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .disabled(isOpeningBluetoothPicker)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.blue)
                    .padding(.top, 1)
                Text(
                    L10n.pick(
                        en: "Pairing tip: Settings > Bluetooth > TM-m30. Ensure the printer is in iOS MFi Bluetooth mode.",
                        de: "Kopplungstipp: Einstellungen > Bluetooth > TM-m30. Stelle sicher, dass der Drucker im iOS-MFi-Modus ist.",
                        ru: "Совет: Настройки > Bluetooth > TM-m30. Убедитесь, что принтер работает в режиме iOS MFi Bluetooth.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        } header: {
            Text(
                L10n.pick(
                    en: "Paired Bluetooth MFi (com.epson.escpos)",
                    de: "Gekoppelt: Bluetooth MFi (com.epson.escpos)",
                    ru: "Bluetooth MFi (com.epson.escpos)",
                    language: lang
                )
            )
        }
    }

    private var manualEntrySection: some View {
        Section {
            TextField(
                L10n.pick(
                    en: "Printer Name (e.g. Front Counter)",
                    de: "Druckername (z. B. Kasse)",
                    ru: "Имя принтера (напр. Касса)",
                    language: lang
                ),
                text: $manualName
            )
            .textContentType(.name)
            .autocorrectionDisabled()

            TextField(
                L10n.pick(
                    en: "Host / IP Address (e.g. 192.168.1.50)",
                    de: "Host / IP-Adresse (z. B. 192.168.1.50)",
                    ru: "Хост / IP-адрес (напр. 192.168.1.50)",
                    language: lang
                ),
                text: $manualHost
            )
            .keyboardType(.numbersAndPunctuation)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            HStack {
                Text(L10n.pick(en: "Port", de: "Port", ru: "Порт", language: lang))
                Spacer()
                TextField("9100", text: $manualPortText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                    .monospacedDigit()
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
                        Image(systemName: "plus.circle.fill")
                    }
                    Text(
                        L10n.pick(
                            en: "Connect & Save",
                            de: "Verbinden & sichern",
                            ru: "Подключить и сохранить",
                            language: lang
                        )
                    )
                    .fontWeight(.semibold)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .disabled(isSubmittingManual)
        } header: {
            Text(
                L10n.pick(
                    en: "Manual IP & Port Entry",
                    de: "Manuelle IP- & Port-Eingabe",
                    ru: "Ручной ввод IP и порта",
                    language: lang
                )
            )
        } footer: {
            Text(
                L10n.pick(
                    en: "Raw ESC/POS prints directly to TCP port 9100 by default.",
                    de: "Natives ESC/POS druckt standardmäßig direkt über TCP-Port 9100.",
                    ru: "Прямой ESC/POS по умолчанию использует порт TCP 9100.",
                    language: lang
                )
            )
        }
    }

    private var savedFavoritesSection: some View {
        Section {
            if appState.savedFavorites.isEmpty {
                Text(
                    L10n.pick(
                        en: "No saved favorites yet. Tap the star icon next to any printer or add one manually.",
                        de: "Noch keine Favoriten gespeichert. Tippe auf den Stern bei einem Drucker oder füge einen manuell hinzu.",
                        ru: "Избранных принтеров пока нет. Нажмите на звёздочку рядом с принтером или добавьте его вручную.",
                        language: lang
                    )
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
            } else {
                ForEach(appState.savedFavorites) { printer in
                    printerRow(printer)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                HapticEngine.warning()
                                appState.deleteFavorite(printer)
                            } label: {
                                Label(L10n.t(.delete, lang), systemImage: "trash")
                            }
                        }
                }
                .onDelete(perform: deleteFavorites)
            }
        } header: {
            Text(
                L10n.pick(
                    en: "Saved Favorites",
                    de: "Gespeicherte Favoriten",
                    ru: "Избранные принтеры",
                    language: lang
                )
            )
        }
    }

    // MARK: - Row Builders

    private func printerRow(_ printer: PrinterEndpoint) -> some View {
        let state = connectionStatus(for: printer)
        let isFav = isFavorite(printer)

        return HStack(spacing: 12) {
            Button {
                HapticEngine.impactLight()
                Task {
                    await appState.connect(to: printer)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: printer.transportType.systemImageName)
                        .font(.body)
                        .foregroundStyle(state == .connected ? .green : .blue)
                        .frame(width: 26)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(printer.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(endpointSubtitle(printer))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    switch state {
                    case .connected:
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    case .connecting:
                        ProgressView()
                            .controlSize(.small)
                    case .idle:
                        EmptyView()
                    }
                }
                .contentShape(Rectangle())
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

            Button {
                HapticEngine.impactLight()
                appState.toggleFavorite(printer)
            } label: {
                Image(systemName: isFav ? "star.fill" : "star")
                    .foregroundStyle(isFav ? .yellow : .secondary)
                    .frame(minWidth: 36, minHeight: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(
                isFav
                    ? L10n.pick(
                        en: "Remove \(printer.name) from Favorites",
                        de: "\(printer.name) aus Favoriten entfernen",
                        ru: "Удалить \(printer.name) из избранного",
                        language: lang
                    )
                    : L10n.pick(
                        en: "Save \(printer.name) to Favorites",
                        de: "\(printer.name) zu Favoriten hinzufügen",
                        ru: "Добавить \(printer.name) в избранное",
                        language: lang
                    )
            )
        }
    }

    private func statusPillLabel(for badge: PrinterHealthBadge) -> some View {
        let color = severityColor(badge.severity)
        return HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(badge.displayTitle(for: lang))
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
        }
    }

    // MARK: - Bindings & Helpers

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

    private var simulatedBadgeBinding: Binding<PrinterHealthBadge> {
        Binding(
            get: { appState.simulatedBadge },
            set: { newValue in
                HapticEngine.impactLight()
                Task {
                    await appState.updateSimulatedBadge(newValue)
                }
            }
        )
    }

    private var activeErrorMessage: String? {
        bluetoothErrorMessage ?? appState.lastErrorMessage
    }

    private enum RowConnectionState: Equatable {
        case idle
        case connecting
        case connected
    }

    private func connectionStatus(for printer: PrinterEndpoint) -> RowConnectionState {
        switch appState.connectionState {
        case .connected(let endpoint) where endpoint.id == printer.id:
            return .connected
        case .connecting(let endpoint) where endpoint.id == printer.id:
            return .connecting
        default:
            return .idle
        }
    }

    private func isFavorite(_ printer: PrinterEndpoint) -> Bool {
        appState.savedFavorites.contains(where: { $0.id == printer.id })
    }

    private func endpointSubtitle(_ printer: PrinterEndpoint) -> String {
        switch printer.transportType {
        case .lanTCP:
            let host = printer.host ?? L10n.pick(
                en: "Unknown",
                de: "Unbekannt",
                ru: "Неизвестно",
                language: lang
            )
            let port = printer.port ?? 9100
            return "\(host):\(port) • \(printer.modelName)"
        case .bluetoothMFi:
            if let serial = printer.serialNumber, !serial.isEmpty {
                return L10n.pick(
                    en: "Serial \(serial) • \(printer.modelName)",
                    de: "Seriennr. \(serial) • \(printer.modelName)",
                    ru: "Серийный № \(serial) • \(printer.modelName)",
                    language: lang
                )
            }
            return "\(printer.transportType.displayName(for: lang)) • \(printer.modelName)"
        case .simulatorMock:
            return L10n.pick(
                en: "Virtual Printer • \(printer.modelName)",
                de: "Virtueller Drucker • \(printer.modelName)",
                ru: "Виртуальный принтер • \(printer.modelName)",
                language: lang
            )
        }
    }

    private func shortSegmentTitle(for badge: PrinterHealthBadge) -> String {
        switch badge {
        case .online:
            return L10n.pick(en: "Online", de: "Online", ru: "Онл.", language: lang)
        case .paperNearEnd:
            return L10n.pick(en: "Low", de: "Knapp", ru: "Мало", language: lang)
        case .paperOut:
            return L10n.pick(en: "Out", de: "Leer", ru: "Нет", language: lang)
        case .coverOpen:
            return L10n.pick(en: "Cover", de: "Deck.", ru: "Крыш.", language: lang)
        case .error:
            return L10n.pick(en: "Error", de: "Fehl.", ru: "Ошиб.", language: lang)
        case .offline:
            return L10n.pick(en: "Offline", de: "Offl.", ru: "Офл.", language: lang)
        case .disconnected:
            return L10n.pick(en: "Off", de: "Aus", ru: "Откл.", language: lang)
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
            de: "Bluetooth-MFi-Kopplung ist nur auf iOS-Geräten verfügbar.",
            ru: "Сопряжение Bluetooth MFi доступно только на устройствах iOS.",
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
                de: "Gib eine IP-Adresse oder einen Hostnamen ein.",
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
                ru: "Порт должен быть в диапазоне от 1 до 65535.",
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

    private func deleteFavorites(at offsets: IndexSet) {
        let targets = offsets.compactMap { index in
            appState.savedFavorites.indices.contains(index) ? appState.savedFavorites[index] : nil
        }
        for endpoint in targets {
            appState.deleteFavorite(endpoint)
        }
        HapticEngine.warning()
    }
}
