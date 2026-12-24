import SwiftUI
#if canImport(ExternalAccessory)
import ExternalAccessory
#endif

/// Native discovery sheet for LAN TCP 9100, Bluetooth MFi (`com.epson.escpos`),
/// manual IP entry, saved favorites, and Simulator Mock Printer simulation.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `List` rows.
public struct PrintersDiscoverySheet: View {
    @Environment(AppState.self) private var appState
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
            .navigationTitle("Printers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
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
                        Label("Troubleshoot", systemImage: "wrench.and.screwdriver")
                    }
                    .accessibilityLabel("Troubleshoot Connection")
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
                .accessibilityLabel("Dismiss Error")
            }
            .padding(.vertical, 2)
        }
    }

    private var simulatorMockSection: some View {
        Section {
            Toggle(isOn: mockToggleBinding) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use Simulator Mock Printer")
                            .font(.body.weight(.medium))
                        Text("Virtual Epson TM-m30 for testing every screen without hardware")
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
                    Text("Simulate Health State")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    statusPillLabel(for: appState.simulatedBadge)
                }

                Picker("Simulated Printer Health", selection: simulatedBadgeBinding) {
                    ForEach(simulatedBadgeOptions) { badge in
                        Text(shortSegmentTitle(for: badge))
                            .tag(badge)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Simulated printer health state")

                Text(appState.healthStatus.summaryMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } header: {
            Text("Simulator Mock Printer")
        } footer: {
            Text("Test Online, Paper Near End, Paper Out, Cover Open, Error, and Offline UI states directly in Xcode Simulator.")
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
                .disabled(appState.isScanningSubnet)

                if appState.isScanningSubnet {
                    ProgressView(value: min(max(appState.subnetScanProgress, 0), 1))
                        .progressViewStyle(.linear)
                        .tint(.blue)
                        .accessibilityLabel("Subnet scan progress")
                }
            }
            .padding(.vertical, 2)

            if appState.discoveredLANPrinters.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "wifi")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No LAN printers discovered yet")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Pull to refresh Bonjour or run Scan Wi-Fi Subnet.")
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
            Text("Discovered LAN Printers (TCP 9100)")
        } footer: {
            Text("Searches Bonjour (_pdl-datastream._tcp, _printer._tcp, _http._tcp) and probes raw TCP port 9100 across your local Wi-Fi subnet.")
        }
    }

    private var bluetoothMFiSection: some View {
        Section {
            if appState.discoveredBluetoothPrinters.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: PrinterTransportType.bluetoothMFi.systemImageName)
                        .foregroundStyle(.secondary)
                    Text("No paired TM-m30 accessories currently connected.")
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
                    Text("Pair Bluetooth MFi Accessory")
                    Spacer()
                }
            }
            .disabled(isOpeningBluetoothPicker)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.blue)
                    .padding(.top, 1)
                Text("Pairing tip: Settings > Bluetooth > TM-m30. Ensure the printer is in iOS MFi Bluetooth mode.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        } header: {
            Text("Paired Bluetooth MFi (com.epson.escpos)")
        }
    }

    private var manualEntrySection: some View {
        Section {
            TextField("Printer Name (e.g. Front Counter)", text: $manualName)
                .textContentType(.name)
                .autocorrectionDisabled()

            TextField("Host / IP Address (e.g. 192.168.1.50)", text: $manualHost)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            HStack {
                Text("Port")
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
                    Text("Connect & Save")
                        .fontWeight(.semibold)
                    Spacer()
                }
            }
            .disabled(isSubmittingManual)
        } header: {
            Text("Manual IP & Port Entry")
        } footer: {
            Text("Raw ESC/POS prints directly to TCP port 9100 by default.")
        }
    }

    private var savedFavoritesSection: some View {
        Section {
            if appState.savedFavorites.isEmpty {
                Text("No saved favorites yet. Tap the star icon next to any printer or add one manually.")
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
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
                .onDelete(perform: deleteFavorites)
            }
        } header: {
            Text("Saved Favorites")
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
            .accessibilityLabel("Connect to \(printer.name)")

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
            .accessibilityLabel(isFav ? "Remove \(printer.name) from Favorites" : "Save \(printer.name) to Favorites")
        }
    }

    private func statusPillLabel(for badge: PrinterHealthBadge) -> some View {
        let color = severityColor(badge.severity)
        return HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(badge.displayTitle)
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
            let host = printer.host ?? "Unknown"
            let port = printer.port ?? 9100
            return "\(host):\(port) • \(printer.modelName)"
        case .bluetoothMFi:
            if let serial = printer.serialNumber, !serial.isEmpty {
                return "Serial \(serial) • \(printer.modelName)"
            }
            return "Bluetooth MFi • \(printer.modelName)"
        case .simulatorMock:
            return "Virtual Printer • \(printer.modelName)"
        }
    }

    private func shortSegmentTitle(for badge: PrinterHealthBadge) -> String {
        switch badge {
        case .online:
            return "Online"
        case .paperNearEnd:
            return "Low"
        case .paperOut:
            return "Out"
        case .coverOpen:
            return "Cover"
        case .error:
            return "Error"
        case .offline:
            return "Offline"
        case .disconnected:
            return "Off"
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
