import SwiftUI

/// Interactive TM-m30 (Model M335B, variant 112) connection troubleshooter and diagnostics sheet.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `List` rows.
public struct TroubleshooterSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                liveDiagnosticsSection
                selfTestGuideSection
                statusSheetGuideSection
                hardwareReferenceSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle(
                L10n.pick(
                    en: "Troubleshooter",
                    de: "Diagnose",
                    ru: "Диагностика",
                    language: lang
                )
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t(.done, lang)) {
                        dismiss()
                    }
                }
            }
        }
    }

    // MARK: - Sections

    private var liveDiagnosticsSection: some View {
        Section {
            targetSummaryRow

            Button {
                HapticEngine.impactMedium()
                Task {
                    await appState.runDiagnostics()
                }
            } label: {
                HStack {
                    if appState.isRunningDiagnostics {
                        ProgressView()
                            .controlSize(.small)
                        Text(
                            L10n.pick(
                                en: "Running Live Diagnostics...",
                                de: "Live-Diagnose läuft…",
                                ru: "Выполняется диагностика…",
                                language: lang
                            )
                        )
                        .fontWeight(.semibold)
                    } else {
                        Image(systemName: "stethoscope")
                        Text(
                            L10n.pick(
                                en: "Run Live Diagnostics",
                                de: "Live-Diagnose starten",
                                ru: "Запустить диагностику",
                                language: lang
                            )
                        )
                        .fontWeight(.semibold)
                    }
                    Spacer()
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .disabled(appState.isRunningDiagnostics)

            if appState.diagnosticsResults.isEmpty {
                ForEach(placeholderChecks) { check in
                    diagnosticsRow(check)
                }
            } else {
                diagnosticsSummaryRow

                ForEach(appState.diagnosticsResults) { check in
                    diagnosticsRow(check)
                }
            }
        } header: {
            Text(
                L10n.pick(
                    en: "Live Diagnostics",
                    de: "Live-Diagnose",
                    ru: "Живая диагностика",
                    language: lang
                )
            )
        } footer: {
            Text(
                L10n.pick(
                    en: "Checks iOS Local Network permission, Bluetooth MFi pairing (com.epson.escpos), TCP port 9100 reachability, and real-time DLE EOT 1..4 status responses.",
                    de: "Prüft iOS-Berechtigung für lokales Netzwerk, Bluetooth-MFi-Kopplung (com.epson.escpos), TCP-Port 9100 und Echtzeit-Status (DLE EOT 1..4).",
                    ru: "Проверяет доступ к локальной сети iOS, сопряжение Bluetooth MFi (com.epson.escpos), доступность TCP-порта 9100 и ответы DLE EOT 1..4.",
                    language: lang
                )
            )
        }
    }

    private var targetSummaryRow: some View {
        HStack(spacing: 12) {
            Image(systemName: appState.activeEndpoint?.transportType.systemImageName ?? "printer.dotmatrix")
                .font(.title3)
                .foregroundStyle(.blue)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(
                    appState.activeEndpoint?.name ?? L10n.pick(
                        en: "No Active Printer Selected",
                        de: "Kein aktiver Drucker ausgewählt",
                        ru: "Активный принтер не выбран",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))

                Text(targetDetailText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var diagnosticsSummaryRow: some View {
        let passCount = appState.diagnosticsResults.filter { $0.status == .pass }.count
        let warningCount = appState.diagnosticsResults.filter { $0.status == .warning }.count
        let failCount = appState.diagnosticsResults.filter { $0.status == .fail }.count

        return HStack(spacing: 16) {
            summaryChip(
                count: passCount,
                label: L10n.pick(en: "Pass", de: "OK", ru: "Ок", language: lang),
                color: .green
            )
            summaryChip(
                count: warningCount,
                label: L10n.pick(en: "Warn", de: "Warn.", ru: "Пред.", language: lang),
                color: .orange
            )
            summaryChip(
                count: failCount,
                label: L10n.pick(en: "Fail", de: "Fehler", ru: "Ошиб.", language: lang),
                color: .red
            )
            Spacer()
        }
        .padding(.vertical, 2)
    }

    private func summaryChip(count: Int, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text("\(count) \(label)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(count > 0 ? color : .secondary)
        }
    }

    private func diagnosticsRow(_ result: DiagnosticsCheckResult) -> some View {
        let visual = statusVisual(for: result.status)

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: visual.icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(visual.color)
                .frame(width: 24)
                .padding(.top, 2)
                .accessibilityLabel(visual.label)

            VStack(alignment: .leading, spacing: 4) {
                Text(result.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(result.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let remediation = result.remediation, !remediation.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lightbulb.fill")
                            .font(.caption2)
                            .foregroundStyle(visual.color)
                            .padding(.top, 2)

                        Text(remediation)
                            .font(.caption)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        visual.color.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var selfTestGuideSection: some View {
        Section {
            ForEach(L10n.tmm30SelfTestSteps(for: lang)) { step in
                troubleshootingStepRow(step, accent: .blue)
            }
        } header: {
            Text(
                L10n.pick(
                    en: "Hardware Self-Test Sheet (TM-m30 M335B)",
                    de: "Hardware-Selbsttestseite (TM-m30 M335B)",
                    ru: "Лист самотестирования (TM-m30 M335B)",
                    language: lang
                )
            )
        } footer: {
            Text(
                L10n.pick(
                    en: "Use the printed Self-Test Sheet to confirm firmware version, interface type, and Bluetooth pairing mode.",
                    de: "Nutze die gedruckte Selbsttestseite, um Firmware-Version, Schnittstelle und Bluetooth-Kopplungsmodus zu prüfen.",
                    ru: "Используйте лист самотестирования для проверки версии прошивки, интерфейса и режима Bluetooth.",
                    language: lang
                )
            )
        }
    }

    private var statusSheetGuideSection: some View {
        Section {
            ForEach(L10n.tmm30StatusSheetSteps(for: lang)) { step in
                troubleshootingStepRow(step, accent: .indigo)
            }
        } header: {
            Text(
                L10n.pick(
                    en: "Network Status Sheet (Find IP Address)",
                    de: "Netzwerkstatusblatt (IP-Adresse finden)",
                    ru: "Лист состояния сети (узнать IP-адрес)",
                    language: lang
                )
            )
        } footer: {
            Text(
                L10n.pick(
                    en: "Prints the current Ethernet/Wi-Fi IP address, subnet mask, gateway, and DHCP state directly from the TM-m30.",
                    de: "Druckt die aktuelle Ethernet-/WLAN-IP-Adresse, Subnetzmaske, Gateway und DHCP-Status direkt aus dem TM-m30.",
                    ru: "Печатает текущий IP-адрес Ethernet/Wi-Fi, маску подсети, шлюз и статус DHCP прямо с TM-m30.",
                    language: lang
                )
            )
        }
    }

    private func troubleshootingStepRow(_ step: LocalizedTroubleshootingStep, accent: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.14))
                    .frame(width: 28, height: 28)
                Text("\(step.id)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(accent)
            }
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: step.icon)
                        .font(.caption)
                        .foregroundStyle(accent)
                    Text(step.title)
                        .font(.subheadline.weight(.semibold))
                }

                Text(step.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 3)
    }

    private var hardwareReferenceSection: some View {
        Section(
            L10n.pick(
                en: "TM-m30 Quick Reference",
                de: "TM-m30 Kurzübersicht",
                ru: "Справка по TM-m30",
                language: lang
            )
        ) {
            referenceRow(
                label: L10n.pick(en: "Target Model", de: "Zielmodell", ru: "Модель", language: lang),
                value: "Epson TM-m30 (M335B / 112)"
            )
            referenceRow(
                label: L10n.pick(en: "LAN Raw Socket", de: "LAN-Rohsocket", ru: "LAN-сокет", language: lang),
                value: "TCP Port 9100"
            )
            referenceRow(
                label: "Bluetooth MFi",
                value: "com.epson.escpos"
            )
            referenceRow(
                label: L10n.pick(en: "Real-Time Status", de: "Echtzeit-Status", ru: "Статус в реал. времени", language: lang),
                value: "DLE EOT 1..4"
            )
            referenceRow(
                label: L10n.pick(en: "Paper Widths", de: "Papierbreiten", ru: "Ширина бумаги", language: lang),
                value: "80mm (576) / 58mm (420)"
            )
        }
    }

    private func referenceRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.monospaced())
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Helpers

    private var targetDetailText: String {
        guard let endpoint = appState.activeEndpoint else {
            return L10n.pick(
                en: "Runs general permission and Bluetooth checks; connect a printer to test TCP 9100 and DLE EOT.",
                de: "Führt allgemeine Berechtigungs- und Bluetooth-Prüfungen aus; verbinde einen Drucker für TCP 9100 und DLE EOT.",
                ru: "Выполняет общую проверку разрешений и Bluetooth; подключите принтер для проверки TCP 9100 и DLE EOT.",
                language: lang
            )
        }
        switch endpoint.transportType {
        case .lanTCP:
            let host = endpoint.host ?? L10n.pick(en: "Unknown", de: "Unbekannt", ru: "Неизвестно", language: lang)
            return "\(endpoint.transportType.displayName(for: lang)) • \(host):\(endpoint.port ?? 9100)"
        case .bluetoothMFi:
            return "\(endpoint.transportType.displayName(for: lang)) • com.epson.escpos"
        case .simulatorMock:
            return L10n.pick(
                en: "Simulator Mock Printer • Simulated \(appState.simulatedBadge.displayTitle(for: lang))",
                de: "Simulator-Testdrucker • Simuliert: \(appState.simulatedBadge.displayTitle(for: lang))",
                ru: "Виртуальный принтер • Имитация: \(appState.simulatedBadge.displayTitle(for: lang))",
                language: lang
            )
        }
    }

    private var placeholderChecks: [DiagnosticsCheckResult] {
        [
            DiagnosticsCheckResult(
                id: "local-network",
                title: L10n.pick(
                    en: "Local Network Permission",
                    de: "Berechtigung für lokales Netzwerk",
                    ru: "Доступ к локальной сети",
                    language: lang
                ),
                status: .pending,
                detail: L10n.pick(
                    en: "Verifies iOS allows Bonjour and TCP 9100 discovery on your Wi-Fi network.",
                    de: "Prüft, ob iOS Bonjour und TCP-9100-Suche im WLAN erlaubt.",
                    ru: "Проверяет, разрешён ли в iOS поиск через Bonjour и TCP 9100 по Wi-Fi.",
                    language: lang
                ),
                remediation: nil
            ),
            DiagnosticsCheckResult(
                id: "bluetooth-mfi",
                title: L10n.pick(
                    en: "Bluetooth MFi Pairing",
                    de: "Bluetooth-MFi-Kopplung",
                    ru: "Сопряжение Bluetooth MFi",
                    language: lang
                ),
                status: .pending,
                detail: L10n.pick(
                    en: "Checks connected accessories supporting com.epson.escpos.",
                    de: "Prüft verbundene Zubehörteile mit com.epson.escpos.",
                    ru: "Проверяет подключённые аксессуары с поддержкой com.epson.escpos.",
                    language: lang
                ),
                remediation: nil
            ),
            DiagnosticsCheckResult(
                id: "tcp-reachability",
                title: L10n.pick(
                    en: "TCP 9100 Reachability",
                    de: "TCP-9100-Erreichbarkeit",
                    ru: "Доступность TCP 9100",
                    language: lang
                ),
                status: .pending,
                detail: L10n.pick(
                    en: "Tests raw socket connectivity to the selected TM-m30 IP address.",
                    de: "Testet die direkte Socket-Verbindung zur gewählten TM-m30-IP-Adresse.",
                    ru: "Проверяет прямое сокет-подключение к выбранному IP-адресу TM-m30.",
                    language: lang
                ),
                remediation: nil
            ),
            DiagnosticsCheckResult(
                id: "dle-eot-ping",
                title: L10n.pick(
                    en: "DLE EOT 1..4 Status Ping",
                    de: "DLE EOT 1..4 Statusabfrage",
                    ru: "Опрос статуса DLE EOT 1..4",
                    language: lang
                ),
                status: .pending,
                detail: L10n.pick(
                    en: "Queries live cover, paper, cutter, and error sensors directly via ESC/POS.",
                    de: "Fragt Deckel-, Papier-, Schneider- und Fehlersensoren direkt über ESC/POS ab.",
                    ru: "Запрашивает датчики крышки, бумаги, резака и ошибок напрямую по ESC/POS.",
                    language: lang
                ),
                remediation: nil
            )
        ]
    }

    private func statusVisual(for status: DiagnosticsStatus) -> (icon: String, color: Color, label: String) {
        switch status {
        case .pass:
            return ("checkmark.circle.fill", .green, L10n.pick(en: "Passed", de: "Bestanden", ru: "Пройдено", language: lang))
        case .warning:
            return ("exclamationmark.triangle.fill", .orange, L10n.pick(en: "Warning", de: "Warnung", ru: "Предупреждение", language: lang))
        case .fail:
            return ("xmark.octagon.fill", .red, L10n.pick(en: "Failed", de: "Fehlgeschlagen", ru: "Ошибка", language: lang))
        case .pending:
            return ("clock.circle", .secondary, L10n.pick(en: "Pending", de: "Ausstehend", ru: "Ожидание", language: lang))
        }
    }
}
