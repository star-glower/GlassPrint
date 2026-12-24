import SwiftUI

public struct GlassStatusPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appLanguage) private var lang
    @State private var pulseExpanded = false

    private let printerName: String
    private let transportType: PrinterTransportType?
    private let health: PrinterHealthStatus
    private let isConnecting: Bool
    private let namespace: Namespace.ID
    private let onTap: () -> Void

    public init(
        printerName: String,
        transportType: PrinterTransportType?,
        health: PrinterHealthStatus,
        isConnecting: Bool,
        namespace: Namespace.ID,
        onTap: @escaping () -> Void
    ) {
        self.printerName = printerName
        self.transportType = transportType
        self.health = health
        self.isConnecting = isConnecting
        self.namespace = namespace
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                statusIndicator
                    .accessibilityHidden(true)

                Image(systemName: transportSymbolName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(displayPrinterName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(displayStatusLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(statusLabelColor)
                        .lineLimit(1)
                }

                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .adaptiveGlassEffect(.regular, in: Capsule(), interactive: true)
        .adaptiveGlassID("printerStatusPill", in: namespace)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(displayPrinterName), \(displayStatusLabel)")
        .accessibilityHint(
            L10n.pick(
                en: "Opens printer quick connect menu",
                de: "Öffnet das Schnellverbindungsmenü für Drucker",
                ru: "Открывает меню быстрого подключения принтера",
                language: lang
            )
        )
        .accessibilityAddTraits(.isButton)
        .onAppear {
            updatePulseAnimation()
        }
        .onChange(of: shouldAnimatePulse) { _, _ in
            updatePulseAnimation()
        }
        .onChange(of: reduceMotion) { _, _ in
            updatePulseAnimation()
        }
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if isConnecting {
            ProgressView()
                .controlSize(.mini)
                .frame(width: 14, height: 14)
        } else {
            ZStack {
                if shouldAnimatePulse {
                    Circle()
                        .fill(statusDotColor.opacity(0.32))
                        .frame(width: 14, height: 14)
                        .scaleEffect(pulseExpanded ? 1.45 : 0.72)
                        .opacity(pulseExpanded ? 0.0 : 0.75)
                }

                Circle()
                    .fill(statusDotColor)
                    .frame(width: 8, height: 8)
                    .overlay {
                        Circle()
                            .strokeBorder(.white.opacity(0.45), lineWidth: 0.75)
                    }
            }
            .frame(width: 14, height: 14)
        }
    }

    private var displayPrinterName: String {
        let trimmed = printerName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L10n.t(.notConnected, lang) : trimmed
    }

    private var displayStatusLabel: String {
        if isConnecting {
            return L10n.t(.connecting, lang)
        }
        return health.badge.displayTitle(for: lang)
    }

    private var transportSymbolName: String {
        switch transportType {
        case .lanTCP:
            return "wifi"
        case .bluetoothMFi:
            return "antenna.radiowaves.left.and.right"
        case .simulatorMock:
            return "cpu"
        case nil:
            return "printer"
        }
    }

    private var statusDotColor: Color {
        switch health.badge.severity {
        case .good:
            return Color(red: 0.16, green: 0.78, blue: 0.42)
        case .warning:
            return Color(red: 0.96, green: 0.65, blue: 0.14)
        case .critical:
            return Color(red: 0.94, green: 0.28, blue: 0.28)
        case .neutral:
            return Color.gray
        }
    }

    private var statusLabelColor: Color {
        if isConnecting {
            return .secondary
        }
        switch health.badge.severity {
        case .good:
            return .secondary
        case .warning:
            return Color(red: 0.85, green: 0.50, blue: 0.05)
        case .critical:
            return Color(red: 0.88, green: 0.22, blue: 0.22)
        case .neutral:
            return .secondary
        }
    }

    private var shouldAnimatePulse: Bool {
        !reduceMotion && !isConnecting && (health.badge.severity == .warning || health.badge.severity == .critical)
    }

    private func updatePulseAnimation() {
        if shouldAnimatePulse {
            pulseExpanded = false
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                pulseExpanded = true
            }
        } else {
            withAnimation(.default) {
                pulseExpanded = false
            }
        }
    }
}
