import SwiftUI

/// Printer settings and maintenance sheet using a clean native `Form`.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `Form` rows.
public struct PrinterSettingsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        NavigationStack {
            Form {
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

                paperSection(settings: $bindableState.settings)
                cutterSection(settings: $bindableState.settings)
                imagingAndEncodingSection(settings: $bindableState.settings)
                cashDrawerSection(settings: $bindableState.settings)
                maintenanceSection
                aboutSection
            }
            .navigationTitle("Printer Settings")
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

    private func paperSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Picker("Paper Width", selection: settings.paperWidth) {
                ForEach(PaperWidth.allCases) { width in
                    Text(width.displayName)
                        .tag(width)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Printable Columns (Font A)")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(settings.wrappedValue.paperWidth.charactersPerLineFontA) chars")
                    .monospacedDigit()
            }
            .font(.footnote)

            HStack {
                Text("Raster Row Bytes")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(settings.wrappedValue.paperWidth.byteWidth) bytes (\(settings.wrappedValue.paperWidth.dotWidth) dots)")
                    .monospacedDigit()
            }
            .font(.footnote)
        } header: {
            Text("Paper Roll")
        } footer: {
            Text("Select 80mm / 576 dots for standard TM-m30 rolls or 58mm / 420 dots when using the roll paper guide.")
        }
    }

    private func cutterSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Toggle("Auto-Cut After Printing", isOn: settings.autoCut)
                .tint(.blue)

            Picker("Cut Mode", selection: settings.cutMode) {
                ForEach(CutMode.allCases) { mode in
                    Text(mode.displayName)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .disabled(!settings.wrappedValue.autoCut)

            Stepper(
                value: extraFeedLinesBinding(settings: settings),
                in: 0...10
            ) {
                HStack {
                    Text("Extra Feed Lines Before Cut")
                    Spacer()
                    Text("\(settings.wrappedValue.extraFeedLinesBeforeCut)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text("Auto-Cutter")
        } footer: {
            Text("Partial cut leaves a small paper tab so receipts don't fall to the floor.")
        }
    }

    private func imagingAndEncodingSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Picker("Default Dithering", selection: settings.defaultDithering) {
                ForEach(DitheringAlgorithm.allCases) { algorithm in
                    Text(algorithm.displayName)
                        .tag(algorithm)
                }
            }

            Text(ditheringDescription(for: settings.wrappedValue.defaultDithering))
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker("Print Darkness", selection: settings.printDarkness) {
                ForEach(PrintDarkness.allCases) { darkness in
                    Text(darkness.displayName)
                        .tag(darkness)
                }
            }
            .pickerStyle(.segmented)

            Text("Adjusts thermal gamma (\(String(format: "%.2f", settings.wrappedValue.printDarkness.gammaValue))) for photos, PDFs, and drawings.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker("Code Page", selection: settings.codePage) {
                ForEach(ESCPOSCodePage.allCases) { page in
                    Text(page.displayName)
                        .tag(page)
                }
            }
        } header: {
            Text("Dithering & Text Encoding")
        } footer: {
            Text("UTF-8 uses FS ( C selection for modern TM-m30 firmware; switch to PC437, WPC1252, or PC858 for legacy international characters.")
        }
    }

    private func cashDrawerSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Toggle("Enable Cash Drawer Kick", isOn: settings.cashDrawerEnabled)
                .tint(.blue)

            Picker("Drawer Pin", selection: settings.cashDrawerPin) {
                ForEach(CashDrawerPin.allCases) { pin in
                    Text(pin.displayName)
                        .tag(pin)
                }
            }
            .pickerStyle(.segmented)
            .disabled(!settings.wrappedValue.cashDrawerEnabled)

            Button {
                HapticEngine.impactMedium()
                Task {
                    await appState.kickCashDrawer()
                }
            } label: {
                HStack {
                    Image(systemName: "tray.and.arrow.up")
                    Text("Kick Cash Drawer")
                        .fontWeight(.medium)
                    Spacer()
                    if appState.isPrinting {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(!settings.wrappedValue.cashDrawerEnabled || appState.isPrinting)
        } header: {
            Text("Cash Drawer (ESC p)")
        } footer: {
            Text("Sends ESC p pulse to the DK port. Most standard cash drawers use Pin 2.")
        }
    }

    private var maintenanceSection: some View {
        Section("Maintenance") {
            Button {
                HapticEngine.impactMedium()
                Task {
                    await appState.printTestPage()
                }
            } label: {
                HStack {
                    Label("Print TM-m30 Test Page", systemImage: "doc.text.magnifyingglass")
                    Spacer()
                    if appState.isPrinting {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(appState.isPrinting)

            Button {
                HapticEngine.impactLight()
                Task {
                    await appState.feedAndCut()
                }
            } label: {
                Label("Feed & Cut", systemImage: "scissors")
            }
            .disabled(appState.isPrinting)

            Button {
                HapticEngine.impactLight()
                appState.showSettingsSheet = false
                dismiss()
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    appState.showMacrosSheet = true
                }
            } label: {
                Label("Quick Hardware Macros", systemImage: "slider.horizontal.3")
            }

            Button {
                HapticEngine.impactLight()
                appState.showSettingsSheet = false
                dismiss()
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    appState.showHistorySheet = true
                }
            } label: {
                Label("Print History", systemImage: "clock.arrow.circlepath")
            }

            Button {
                HapticEngine.impactLight()
                appState.showSettingsSheet = false
                dismiss()
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    appState.showTroubleshooterSheet = true
                }
            } label: {
                Label("Open Troubleshooter", systemImage: "wrench.and.screwdriver")
            }

            Button {
                HapticEngine.impactLight()
                appState.showSettingsSheet = false
                dismiss()
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    appState.openSetupFlow()
                }
            } label: {
                Label("Run Printer Setup Flow", systemImage: "sparkles")
            }
        }
    }

    private var aboutSection: some View {
        Section {
            aboutRow(label: "App", value: "GlassPrint")
            aboutRow(label: "Printer Target", value: "Epson TM-m30 (M335B / 112)")
            aboutRow(label: "Driver Stack", value: "Zero Proprietary SDKs")
            aboutRow(label: "Protocol", value: "Native ESC/POS")
            aboutRow(label: "Transports", value: "TCP 9100 & MFi Bluetooth")

            Text("GlassPrint speaks raw ESC/POS directly to the Epson TM-m30 (M335B / 112) over Wi-Fi/Ethernet TCP 9100 and MFi External Accessory (com.epson.escpos) with zero proprietary SDKs.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.vertical, 2)
        } header: {
            Text("About")
        }
    }

    // MARK: - Helpers

    private func aboutRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private func extraFeedLinesBinding(settings: Binding<PrinterSettings>) -> Binding<Int> {
        Binding(
            get: { Int(settings.wrappedValue.extraFeedLinesBeforeCut) },
            set: { newValue in
                let clamped = min(max(newValue, 0), 10)
                settings.wrappedValue.extraFeedLinesBeforeCut = UInt8(clamped)
            }
        )
    }

    private func ditheringDescription(for algorithm: DitheringAlgorithm) -> String {
        switch algorithm {
        case .atkinson:
            return "Atkinson preserves crisp high-contrast detail ideal for thermal receipts and portraits."
        case .floydSteinberg:
            return "Floyd-Steinberg diffuses full quantization error for smooth tonal gradients."
        case .bayer4x4:
            return "Bayer 4×4 applies an ordered halftone pattern great for retro graphics and stylized shading."
        case .sierraLite:
            return "Sierra Lite delivers fast, balanced error diffusion with reduced grain."
        case .threshold:
            return "Threshold produces sharp solid black/white output best for logos, diagrams, and text."
        }
    }
}
