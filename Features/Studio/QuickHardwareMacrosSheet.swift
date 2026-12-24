import SwiftUI

/// Quick hardware macro controls for Epson TM-m30 printers.
/// Uses a clean native `Form` with zero Liquid Glass modifiers on scrolling rows.
public struct QuickHardwareMacrosSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var activeActionID: String?

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        NavigationStack {
            Form {
                feedbackSection
                printerSummarySection
                darknessSection(settings: $bindableState.settings)
                copiesSection(copies: $bindableState.printCopies)
                feedAndCutSection
                diagnosticsSection
            }
            .navigationTitle("Quick Macros")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var feedbackSection: some View {
        if let errorMessage = appState.lastErrorMessage {
            Section {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        } else if let toastMessage = appState.statusToastMessage {
            Section {
                Label(toastMessage, systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.green)
            }
        }
    }

    private var printerSummarySection: some View {
        Section {
            HStack {
                Image(systemName: appState.activeEndpoint?.transportType.systemImageName ?? "printer")
                    .foregroundStyle(isConnected ? .green : .secondary)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.activeEndpoint?.name ?? "No Printer Connected")
                        .font(.subheadline.weight(.medium))
                    Text(summarySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()

                Text(isConnected ? "Ready" : "Offline")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isConnected ? .green : .secondary)
            }
        }
    }

    private func darknessSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Picker("Print Darkness", selection: settings.printDarkness) {
                ForEach(PrintDarkness.allCases) { darkness in
                    Text(darkness.displayName)
                        .tag(darkness)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Print Darkness")
        } footer: {
            Text("Adjusts thermal print density preset (Light, Normal, Dark, Extra Crisp) for upcoming TM-m30 print jobs.")
        }
    }

    private func copiesSection(copies: Binding<Int>) -> some View {
        Section {
            Stepper(value: copies, in: 1...10) {
                HStack {
                    Text("Copies")
                    Spacer()
                    Text("\(copies.wrappedValue)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text("Print Copies")
        } footer: {
            Text(copiesFooterText)
        }
    }

    private var feedAndCutSection: some View {
        Section {
            macroButton(
                id: "feed3",
                title: "Feed 3 Lines",
                subtitle: "Advance paper gently past printhead",
                commandBadge: "ESC d 3",
                systemImage: "arrow.down.to.line.compact",
                tint: .blue
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.feed(lines: 3)
                }
                await appState.sendRawHardwareMacro(name: "Feed 3 Lines", data: data)
            }

            macroButton(
                id: "feed6",
                title: "Feed 6 Lines",
                subtitle: "Extra clearance before manual tearing",
                commandBadge: "ESC d 6",
                systemImage: "arrow.down.to.line",
                tint: .blue
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.feed(lines: 6)
                }
                await appState.sendRawHardwareMacro(name: "Feed 6 Lines", data: data)
            }

            macroButton(
                id: "partialCut",
                title: "Partial Cut",
                subtitle: "Leaves a small tab holding the slip",
                commandBadge: "GS V 66 0",
                systemImage: "scissors",
                tint: .indigo
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.cut(mode: .partial, feedMotionUnits: 0)
                }
                await appState.sendRawHardwareMacro(name: "Partial Cut", data: data)
            }

            macroButton(
                id: "fullCut",
                title: "Full Cut",
                subtitle: "Cleanly detaches receipt from the roll",
                commandBadge: "GS V 65 0",
                systemImage: "scissors.badge.ellipsis",
                tint: .indigo
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.cut(mode: .full, feedMotionUnits: 0)
                }
                await appState.sendRawHardwareMacro(name: "Full Cut", data: data)
            }

            macroButton(
                id: "feedAndCut",
                title: "Feed & Cut",
                subtitle: "Uses configured feed lines and cut mode",
                commandBadge: appState.settings.cutMode.displayName,
                systemImage: "doc.badge.arrow.up",
                tint: .teal,
                haptic: .medium
            ) {
                await appState.feedAndCut()
            }
        } header: {
            Text("Paper Feed & Cut Macros")
        } footer: {
            Text("Sends raw ESC/POS paper motion and cutter commands immediately without resetting printer state.")
        }
    }

    private var diagnosticsSection: some View {
        Section {
            macroButton(
                id: "testPage",
                title: "Print TM-m30 Test Page",
                subtitle: "Verify connection, fonts, raster, and cutter",
                commandBadge: "Test",
                systemImage: "doc.text.magnifyingglass",
                tint: .green,
                haptic: .medium
            ) {
                await appState.printTestPage()
            }

            macroButton(
                id: "widthRuler",
                title: "Print Width Calibration Slip",
                subtitle: "\(appState.settings.paperWidth.charactersPerLineFontA) col Font A / \(appState.settings.paperWidth.charactersPerLineFontB) col Font B ruler",
                commandBadge: "Ruler",
                systemImage: "ruler",
                tint: .orange,
                haptic: .medium
            ) {
                let data = Self.buildWidthCalibrationSlip(settings: appState.settings)
                await appState.sendRawHardwareMacro(name: "Width Calibration Slip", data: data)
            }

            macroButton(
                id: "cashDrawer",
                title: "Kick Cash Drawer",
                subtitle: appState.settings.cashDrawerPin.displayName,
                commandBadge: "ESC p",
                systemImage: "tray.and.arrow.up",
                tint: .purple,
                haptic: .medium
            ) {
                await appState.kickCashDrawer()
            }
        } header: {
            Text("Diagnostic & Utility Slips")
        } footer: {
            Text("The calibration slip prints exact column rulers and side-by-side Font A (12×24) vs Font B (9×17) samples to check roll margins.")
        }
    }

    // MARK: - Helpers

    private enum MacroHaptic {
        case light
        case medium
    }

    private func macroButton(
        id: String,
        title: String,
        subtitle: String,
        commandBadge: String,
        systemImage: String,
        tint: Color,
        haptic: MacroHaptic = .light,
        action: @escaping @MainActor () async -> Void
    ) -> some View {
        let isRunning = (activeActionID == id)
        let isDisabled = appState.isPrinting || activeActionID != nil

        return Button {
            switch haptic {
            case .light:
                HapticEngine.impactLight()
            case .medium:
                HapticEngine.impactMedium()
            }
            activeActionID = id
            Task { @MainActor in
                await action()
                if activeActionID == id {
                    activeActionID = nil
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                    .foregroundStyle(tint)
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 8)

                if isRunning {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text(commandBadge)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .disabled(isDisabled)
    }

    private var isConnected: Bool {
        if case .connected = appState.connectionState {
            return true
        }
        return false
    }

    private var summarySubtitle: String {
        let width = appState.settings.paperWidth
        return "\(width.displayName) · \(width.charactersPerLineFontA) cols Font A"
    }

    private var copiesFooterText: String {
        if appState.printCopies == 1 {
            return "Prints 1 copy per studio job. Hardware feed, cut, and drawer macros always execute once."
        }
        return "Prints \(appState.printCopies) copies per studio job. Hardware feed, cut, and drawer macros always execute once."
    }

    // MARK: - Width Calibration Slip Builder

    private static func buildWidthCalibrationSlip(settings: PrinterSettings) -> Data {
        let paperWidth = settings.paperWidth
        let fontAColumns = paperWidth.charactersPerLineFontA
        let fontBColumns = paperWidth.charactersPerLineFontB

        return ESCPOSBuilder.build(paperWidth: paperWidth) { builder in
            builder.initialize()
            builder.codePage(settings.codePage)

            builder.alignment(.center)
            builder.bold(true)
            builder.line("WIDTH CALIBRATION RULER")
            builder.bold(false)
            builder.line("\(paperWidth.displayName) - TM-m30")

            builder.alignment(.left)
            builder.horizontalRule(character: "=")

            // Font A Ruler (48 cols on 80mm, 35 cols on 58mm)
            builder.font(.fontA)
            builder.bold(true)
            builder.line("FONT A - \(fontAColumns) COLS (12x24)", wrap: false)
            builder.bold(false)
            builder.line(tensRulerLine(columns: fontAColumns), wrap: false)
            builder.line(onesRulerLine(columns: fontAColumns), wrap: false)
            builder.line(edgeBracketLine(columns: fontAColumns), wrap: false)
            builder.line()

            // Font B Ruler (64 cols on 80mm, 46 cols on 58mm)
            builder.font(.fontB)
            builder.bold(true)
            builder.line("FONT B - \(fontBColumns) COLS (9x17)", wrap: false)
            builder.bold(false)
            builder.line(tensRulerLine(columns: fontBColumns), wrap: false)
            builder.line(onesRulerLine(columns: fontBColumns), wrap: false)
            builder.line(edgeBracketLine(columns: fontBColumns), wrap: false)
            builder.line()

            // Font A vs Font B Comparison
            builder.font(.fontA)
            builder.horizontalRule(character: "-")
            builder.bold(true)
            builder.line("FONT A vs FONT B COMPARISON")
            builder.bold(false)
            builder.columns(left: "Font A (12x24)", right: "\(fontAColumns) cols")
            builder.columns(left: "Font B (9x17)", right: "\(fontBColumns) cols")
            builder.line()

            let sampleText = "ABCabc 0123456789 +-*/=()[]"
            let comparisonBar = "|------------------------------|"

            builder.font(.fontA)
            builder.line("A: \(sampleText)", wrap: false)
            builder.line(comparisonBar, wrap: false)
            builder.line()

            builder.font(.fontB)
            builder.line("B: \(sampleText)", wrap: false)
            builder.line(comparisonBar, wrap: false)

            builder.font(.fontA)
            builder.horizontalRule(character: "-")
            builder.alignment(.center)
            builder.line("Outer | marks should align with edges.")
            builder.alignment(.left)

            builder.feed(lines: max(settings.extraFeedLinesBeforeCut, 3))
            if settings.autoCut {
                builder.cut(mode: settings.cutMode, feedMotionUnits: 0)
            }
        }
    }

    private static func tensRulerLine(columns: Int) -> String {
        guard columns > 0 else { return "" }
        return (1...columns).map { index -> String in
            if index % 10 == 0 {
                return String((index / 10) % 10)
            }
            return " "
        }.joined()
    }

    private static func onesRulerLine(columns: Int) -> String {
        guard columns > 0 else { return "" }
        return (1...columns).map { String($0 % 10) }.joined()
    }

    private static func edgeBracketLine(columns: Int) -> String {
        guard columns >= 2 else { return String(repeating: "|", count: max(columns, 0)) }
        return "|" + String(repeating: "-", count: columns - 2) + "|"
    }
}
