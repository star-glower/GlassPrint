import SwiftUI

/// Interactive TM-m30 (Model M335B, variant 112) connection troubleshooter and diagnostics sheet.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `List` rows.
public struct TroubleshooterSheet: View {
    @Environment(AppState.self) private var appState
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
            .navigationTitle("Troubleshooter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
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
                        Text("Running Live Diagnostics...")
                            .fontWeight(.semibold)
                    } else {
                        Image(systemName: "stethoscope")
                        Text("Run Live Diagnostics")
                            .fontWeight(.semibold)
                    }
                    Spacer()
                }
                .padding(.vertical, 2)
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
            Text("Live Diagnostics")
        } footer: {
            Text("Checks iOS Local Network permission, Bluetooth MFi pairing (com.epson.escpos), TCP port 9100 reachability, and real-time DLE EOT 1..4 status responses.")
        }
    }

    private var targetSummaryRow: some View {
        HStack(spacing: 12) {
            Image(systemName: appState.activeEndpoint?.transportType.systemImageName ?? "printer.dotmatrix")
                .font(.title3)
                .foregroundStyle(.blue)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(appState.activeEndpoint?.name ?? "No Active Printer Selected")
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
            summaryChip(count: passCount, label: "Pass", color: .green)
            summaryChip(count: warningCount, label: "Warn", color: .orange)
            summaryChip(count: failCount, label: "Fail", color: .red)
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
            ForEach(PrinterDiagnosticsService.tmm30SelfTestSteps) { step in
                troubleshootingStepRow(step, accent: .blue)
            }
        } header: {
            Text("Hardware Self-Test Sheet (TM-m30 M335B)")
        } footer: {
            Text("Use the printed Self-Test Sheet to confirm firmware version, interface type, and Bluetooth pairing mode.")
        }
    }

    private var statusSheetGuideSection: some View {
        Section {
            ForEach(PrinterDiagnosticsService.tmm30StatusSheetSteps) { step in
                troubleshootingStepRow(step, accent: .indigo)
            }
        } header: {
            Text("Network Status Sheet (Find IP Address)")
        } footer: {
            Text("Prints the current Ethernet/Wi-Fi IP address, subnet mask, gateway, and DHCP state directly from the TM-m30.")
        }
    }

    private func troubleshootingStepRow(_ step: TroubleshootingStep, accent: Color) -> some View {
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
        Section("TM-m30 Quick Reference") {
            referenceRow(label: "Target Model", value: "Epson TM-m30 (M335B / 112)")
            referenceRow(label: "LAN Raw Socket", value: "TCP Port 9100")
            referenceRow(label: "Bluetooth MFi", value: "com.epson.escpos")
            referenceRow(label: "Real-Time Status", value: "DLE EOT 1..4")
            referenceRow(label: "Paper Widths", value: "80mm (576) / 58mm (420)")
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
            return "Runs general permission and Bluetooth checks; connect a printer to test TCP 9100 and DLE EOT."
        }
        switch endpoint.transportType {
        case .lanTCP:
            return "LAN TCP • \(endpoint.host ?? "Unknown"):\(endpoint.port ?? 9100)"
        case .bluetoothMFi:
            return "Bluetooth MFi • com.epson.escpos"
        case .simulatorMock:
            return "Simulator Mock Printer • Simulated \(appState.simulatedBadge.displayTitle)"
        }
    }

    private var placeholderChecks: [DiagnosticsCheckResult] {
        [
            DiagnosticsCheckResult(
                id: "local-network",
                title: "Local Network Permission",
                status: .pending,
                detail: "Verifies iOS allows Bonjour and TCP 9100 discovery on your Wi-Fi network.",
                remediation: nil
            ),
            DiagnosticsCheckResult(
                id: "bluetooth-mfi",
                title: "Bluetooth MFi Pairing",
                status: .pending,
                detail: "Checks connected accessories supporting com.epson.escpos.",
                remediation: nil
            ),
            DiagnosticsCheckResult(
                id: "tcp-reachability",
                title: "TCP 9100 Reachability",
                status: .pending,
                detail: "Tests raw socket connectivity to the selected TM-m30 IP address.",
                remediation: nil
            ),
            DiagnosticsCheckResult(
                id: "dle-eot-ping",
                title: "DLE EOT 1..4 Status Ping",
                status: .pending,
                detail: "Queries live cover, paper, cutter, and error sensors directly via ESC/POS.",
                remediation: nil
            )
        ]
    }

    private func statusVisual(for status: DiagnosticsStatus) -> (icon: String, color: Color, label: String) {
        switch status {
        case .pass:
            return ("checkmark.circle.fill", .green, "Passed")
        case .warning:
            return ("exclamationmark.triangle.fill", .orange, "Warning")
        case .fail:
            return ("xmark.octagon.fill", .red, "Failed")
        case .pending:
            return ("clock.circle", .secondary, "Pending")
        }
    }
}
