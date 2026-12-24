import SwiftUI

/// Quick hardware macro controls for Epson TM-m30 printers.
/// Uses a clean native `Form` with zero Liquid Glass modifiers on scrolling rows.
public struct QuickHardwareMacrosSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var lang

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
            .navigationTitle(L10n.pick(en: "Quick Macros", de: "Schnellmakros", ru: "Быстрые макросы", language: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.t(.done, lang)) {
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
                    Text(appState.activeEndpoint?.name ?? L10n.t(.notConnected, lang))
                        .font(.subheadline.weight(.medium))
                    Text(summarySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()

                Text(
                    isConnected
                        ? L10n.pick(en: "Ready", de: "Bereit", ru: "Готов", language: lang)
                        : L10n.pick(en: "Offline", de: "Offline", ru: "Офлайн", language: lang)
                )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isConnected ? .green : .secondary)
            }
        }
    }

    private func darknessSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Picker(
                L10n.pick(en: "Print Darkness", de: "Druckdichte", ru: "Плотность печати", language: lang),
                selection: settings.printDarkness
            ) {
                ForEach(PrintDarkness.allCases) { darkness in
                    Text(darkness.displayName(for: lang))
                        .tag(darkness)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text(L10n.pick(en: "Print Darkness", de: "Druckdichte", ru: "Плотность печати", language: lang))
        } footer: {
            Text(L10n.pick(
                en: "Adjusts thermal print density preset (Light, Normal, Dark, Extra Crisp) for upcoming TM-m30 print jobs.",
                de: "Passt die Thermodruck-Dichte (Hell, Normal, Dunkel, Extra scharf) für kommende TM-m30-Druckaufträge an.",
                ru: "Выбирает плотность термопечати (Светлая, Обычная, Тёмная, Чёткая) для следующих заданий TM-m30.",
                language: lang
            ))
        }
    }

    private func copiesSection(copies: Binding<Int>) -> some View {
        Section {
            Stepper(value: copies, in: 1...10) {
                HStack {
                    Text(L10n.pick(en: "Copies", de: "Kopien", ru: "Копии", language: lang))
                    Spacer()
                    Text("\(copies.wrappedValue)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text(L10n.pick(en: "Print Copies", de: "Druckkopien", ru: "Количество копий", language: lang))
        } footer: {
            Text(copiesFooterText)
        }
    }

    private var feedAndCutSection: some View {
        Section {
            macroButton(
                id: "feed3",
                title: L10n.pick(en: "Feed 3 Lines", de: "3 Zeilen vorschieben", ru: "Протянуть 3 строки", language: lang),
                subtitle: L10n.pick(
                    en: "Advance paper gently past printhead",
                    de: "Papier leicht über den Druckkopf schieben",
                    ru: "Слегка протянуть бумагу за термоголовку",
                    language: lang
                ),
                commandBadge: "ESC d 3",
                systemImage: "arrow.down.to.line.compact",
                tint: .blue
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.feed(lines: 3)
                }
                let name = L10n.pick(en: "Feed 3 Lines", de: "3 Zeilen vorschieben", ru: "Протяжка 3 строк", language: lang)
                await appState.sendRawHardwareMacro(name: name, data: data)
            }

            macroButton(
                id: "feed6",
                title: L10n.pick(en: "Feed 6 Lines", de: "6 Zeilen vorschieben", ru: "Протянуть 6 строк", language: lang),
                subtitle: L10n.pick(
                    en: "Extra clearance before manual tearing",
                    de: "Mehr Abstand zum Abreißen von Hand",
                    ru: "Дополнительный запас для отрыва вручную",
                    language: lang
                ),
                commandBadge: "ESC d 6",
                systemImage: "arrow.down.to.line",
                tint: .blue
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.feed(lines: 6)
                }
                let name = L10n.pick(en: "Feed 6 Lines", de: "6 Zeilen vorschieben", ru: "Протяжка 6 строк", language: lang)
                await appState.sendRawHardwareMacro(name: name, data: data)
            }

            macroButton(
                id: "partialCut",
                title: L10n.pick(en: "Partial Cut", de: "Teilschnitt", ru: "Частичный отрез", language: lang),
                subtitle: L10n.pick(
                    en: "Leaves a small tab holding the slip",
                    de: "Lässt eine kleine Haltelasche stehen",
                    ru: "Оставляет небольшой мостик на бумаге",
                    language: lang
                ),
                commandBadge: "GS V 66 0",
                systemImage: "scissors",
                tint: .indigo
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.cut(mode: .partial, feedMotionUnits: 0)
                }
                let name = L10n.pick(en: "Partial Cut", de: "Teilschnitt", ru: "Частичный отрез", language: lang)
                await appState.sendRawHardwareMacro(name: name, data: data)
            }

            macroButton(
                id: "fullCut",
                title: L10n.pick(en: "Full Cut", de: "Vollschnitt", ru: "Полный отрез", language: lang),
                subtitle: L10n.pick(
                    en: "Cleanly detaches receipt from the roll",
                    de: "Trennt den Bon sauber von der Rolle",
                    ru: "Полностью отделяет чек от рулона",
                    language: lang
                ),
                commandBadge: "GS V 65 0",
                systemImage: "scissors.badge.ellipsis",
                tint: .indigo
            ) {
                let data = ESCPOSBuilder.build(paperWidth: appState.settings.paperWidth) { builder in
                    builder.cut(mode: .full, feedMotionUnits: 0)
                }
                let name = L10n.pick(en: "Full Cut", de: "Vollschnitt", ru: "Полный отрез", language: lang)
                await appState.sendRawHardwareMacro(name: name, data: data)
            }

            macroButton(
                id: "feedAndCut",
                title: L10n.t(.feedAndCut, lang),
                subtitle: L10n.pick(
                    en: "Uses configured feed lines and cut mode",
                    de: "Nutzt eingestellte Zeilen und Schnittart",
                    ru: "Использует заданный отступ и режим отреза",
                    language: lang
                ),
                commandBadge: appState.settings.cutMode.displayName(for: lang),
                systemImage: "doc.badge.arrow.up",
                tint: .teal,
                haptic: .medium
            ) {
                await appState.feedAndCut()
            }
        } header: {
            Text(L10n.pick(en: "Paper Feed & Cut Macros", de: "Vorschub- & Schnittmakros", ru: "Протяжка и отрез бумаги", language: lang))
        } footer: {
            Text(L10n.pick(
                en: "Sends raw ESC/POS paper motion and cutter commands immediately without resetting printer state.",
                de: "Sendet direkte ESC/POS-Vorschub- und Schnittbefehle sofort ohne Zurücksetzen des Druckerstatus.",
                ru: "Мгновенно отправляет команды протяжки и отреза ESC/POS без сброса состояния принтера.",
                language: lang
            ))
        }
    }

    private var diagnosticsSection: some View {
        let fontAColumns = appState.settings.paperWidth.charactersPerLineFontA
        let fontBColumns = appState.settings.paperWidth.charactersPerLineFontB

        return Section {
            macroButton(
                id: "testPage",
                title: L10n.pick(en: "Print TM-m30 Test Page", de: "TM-m30-Testseite drucken", ru: "Печать тест-страницы TM-m30", language: lang),
                subtitle: L10n.pick(
                    en: "Verify connection, fonts, raster, and cutter",
                    de: "Verbindung, Schriften, Raster und Schnitt prüfen",
                    ru: "Проверить связь, шрифты, растр и нож",
                    language: lang
                ),
                commandBadge: L10n.pick(en: "Test", de: "Test", ru: "Тест", language: lang),
                systemImage: "doc.text.magnifyingglass",
                tint: .green,
                haptic: .medium
            ) {
                await appState.printTestPage()
            }

            macroButton(
                id: "widthRuler",
                title: L10n.pick(
                    en: "Print Width Calibration Slip",
                    de: "Breitenkalibrierungsbon drucken",
                    ru: "Печать линейки калибровки ширины",
                    language: lang
                ),
                subtitle: L10n.pick(
                    en: "\(fontAColumns) col Font A / \(fontBColumns) col Font B ruler",
                    de: "\(fontAColumns) Sp. Schrift A / \(fontBColumns) Sp. Schrift B",
                    ru: "\(fontAColumns) симв. Шрифт A / \(fontBColumns) симв. Шрифт B",
                    language: lang
                ),
                commandBadge: L10n.pick(en: "Ruler", de: "Lineal", ru: "Линейка", language: lang),
                systemImage: "ruler",
                tint: .orange,
                haptic: .medium
            ) {
                let data = Self.buildWidthCalibrationSlip(settings: appState.settings, language: lang)
                let name = L10n.pick(
                    en: "Width Calibration Slip",
                    de: "Breitenkalibrierungsbon",
                    ru: "Линейка калибровки ширины",
                    language: lang
                )
                await appState.sendRawHardwareMacro(name: name, data: data)
            }

            macroButton(
                id: "cashDrawer",
                title: L10n.pick(en: "Kick Cash Drawer", de: "Kassenschublade öffnen", ru: "Открыть денежный ящик", language: lang),
                subtitle: appState.settings.cashDrawerPin.displayName(for: lang),
                commandBadge: "ESC p",
                systemImage: "tray.and.arrow.up",
                tint: .purple,
                haptic: .medium
            ) {
                await appState.kickCashDrawer()
            }
        } header: {
            Text(L10n.pick(en: "Diagnostic & Utility Slips", de: "Diagnose- & Hilfsbons", ru: "Диагностика и калибровка", language: lang))
        } footer: {
            Text(L10n.pick(
                en: "The calibration slip prints exact column rulers and side-by-side Font A (12×24) vs Font B (9×17) samples to check roll margins.",
                de: "Der Kalibrierungsbon druckt exakte Spaltenlineale und einen Vergleich von Schrift A (12×24) und Schrift B (9×17) zur Randprüfung.",
                ru: "Лист калибровки печатает точные линейки столбцов и сравнение шрифта A (12×24) и шрифта B (9×17) для проверки полей.",
                language: lang
            ))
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
        return L10n.pick(
            en: "\(width.displayName(for: lang)) · \(width.charactersPerLineFontA) cols Font A",
            de: "\(width.displayName(for: lang)) · \(width.charactersPerLineFontA) Sp. Schrift A",
            ru: "\(width.displayName(for: lang)) · \(width.charactersPerLineFontA) симв. Шрифт A",
            language: lang
        )
    }

    private var copiesFooterText: String {
        let count = appState.printCopies
        if count == 1 {
            return L10n.pick(
                en: "Prints 1 copy per studio job. Hardware feed, cut, and drawer macros always execute once.",
                de: "Druckt 1 Kopie pro Studio-Auftrag. Vorschub-, Schnitt- und Schubladen-Makros laufen immer einmal.",
                ru: "Печатает 1 копию на задание студии. Макросы протяжки, отреза и ящика всегда выполняются один раз.",
                language: lang
            )
        }
        return L10n.pick(
            en: "Prints \(count) copies per studio job. Hardware feed, cut, and drawer macros always execute once.",
            de: "Druckt \(count) Kopien pro Studio-Auftrag. Vorschub-, Schnitt- und Schubladen-Makros laufen immer einmal.",
            ru: "Печатает копий: \(count) на задание студии. Макросы протяжки, отреза и ящика всегда выполняются один раз.",
            language: lang
        )
    }

    // MARK: - Width Calibration Slip Builder

    private static func buildWidthCalibrationSlip(settings: PrinterSettings, language: AppLanguage) -> Data {
        let paperWidth = settings.paperWidth
        let fontAColumns = paperWidth.charactersPerLineFontA
        let fontBColumns = paperWidth.charactersPerLineFontB

        return ESCPOSBuilder.build(paperWidth: paperWidth) { builder in
            builder.initialize()
            builder.codePage(settings.codePage)

            builder.alignment(.center)
            builder.bold(true)
            builder.line(L10n.pick(
                en: "WIDTH CALIBRATION RULER",
                de: "BREITENKALIBRIERUNG",
                ru: "КАЛИБРОВКА ШИРИНЫ",
                language: language
            ))
            builder.bold(false)
            builder.line("\(paperWidth.displayName(for: language)) - TM-m30")

            builder.alignment(.left)
            builder.horizontalRule(character: "=")

            // Font A Ruler (48 cols on 80mm, 35 cols on 58mm)
            builder.font(.fontA)
            builder.bold(true)
            builder.line(L10n.pick(
                en: "FONT A - \(fontAColumns) COLS (12x24)",
                de: "SCHRIFT A - \(fontAColumns) SP. (12x24)",
                ru: "ШРИФТ A - \(fontAColumns) СИМВ. (12x24)",
                language: language
            ), wrap: false)
            builder.bold(false)
            builder.line(tensRulerLine(columns: fontAColumns), wrap: false)
            builder.line(onesRulerLine(columns: fontAColumns), wrap: false)
            builder.line(edgeBracketLine(columns: fontAColumns), wrap: false)
            builder.line()

            // Font B Ruler (64 cols on 80mm, 46 cols on 58mm)
            builder.font(.fontB)
            builder.bold(true)
            builder.line(L10n.pick(
                en: "FONT B - \(fontBColumns) COLS (9x17)",
                de: "SCHRIFT B - \(fontBColumns) SP. (9x17)",
                ru: "ШРИФТ B - \(fontBColumns) СИМВ. (9x17)",
                language: language
            ), wrap: false)
            builder.bold(false)
            builder.line(tensRulerLine(columns: fontBColumns), wrap: false)
            builder.line(onesRulerLine(columns: fontBColumns), wrap: false)
            builder.line(edgeBracketLine(columns: fontBColumns), wrap: false)
            builder.line()

            // Font A vs Font B Comparison
            builder.font(.fontA)
            builder.horizontalRule(character: "-")
            builder.bold(true)
            builder.line(L10n.pick(
                en: "FONT A vs FONT B COMPARISON",
                de: "SCHRIFT A vs. SCHRIFT B",
                ru: "СРАВНЕНИЕ ШРИФТА A И B",
                language: language
            ))
            builder.bold(false)
            builder.columns(
                left: L10n.pick(en: "Font A (12x24)", de: "Schrift A (12x24)", ru: "Шрифт A (12x24)", language: language),
                right: L10n.pick(en: "\(fontAColumns) cols", de: "\(fontAColumns) Sp.", ru: "\(fontAColumns) симв.", language: language)
            )
            builder.columns(
                left: L10n.pick(en: "Font B (9x17)", de: "Schrift B (9x17)", ru: "Шрифт B (9x17)", language: language),
                right: L10n.pick(en: "\(fontBColumns) cols", de: "\(fontBColumns) Sp.", ru: "\(fontBColumns) симв.", language: language)
            )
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
            builder.line(L10n.pick(
                en: "Outer | marks should align with edges.",
                de: "Äußere |-Marken sollten an den Rändern liegen.",
                ru: "Крайние метки | должны совпадать с краями.",
                language: language
            ))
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
