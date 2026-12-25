import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Printer settings and maintenance sheet using a clean native `Form`.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `Form` rows.
public struct PrinterSettingsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    @State private var copiedLinkExample: String?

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

                languageSection
                paperSection(settings: $bindableState.settings)
                cutterSection(settings: $bindableState.settings)
                imagingAndEncodingSection(settings: $bindableState.settings)
                cashDrawerSection(settings: $bindableState.settings)
                shortcutsSection(settings: $bindableState.settings)
                maintenanceSection
                aboutSection
            }
            .navigationTitle(L10n.pick(
                en: "Printer Settings",
                de: "Druckereinstellungen",
                ru: "Настройки принтера",
                language: lang
            ))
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

    private var languageSection: some View {
        Section {
            ForEach(AppLanguage.allCases) { language in
                let isSelected = appState.settings.appLanguage == language
                Button {
                    if !isSelected {
                        HapticEngine.impactLight()
                        appState.setLanguage(language)
                    }
                } label: {
                    HStack(spacing: 12) {
                        Text(language.flag)
                            .font(.title3)
                        Text(language.nativeDisplayName)
                            .foregroundStyle(.primary)
                            .fontWeight(isSelected ? .semibold : .regular)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(.blue)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(language.nativeDisplayName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        } header: {
            Text(L10n.t(.languageTitle, lang))
        } footer: {
            Text(L10n.pick(
                en: "Russian automatically selects PC866 (Cyrillic) for thermal printing; German and English use WPC1252. UTF-8 is optional below for newer TM-m30 firmware.",
                de: "Russisch wählt automatisch PC866 (Kyrillisch) für den Thermodruck; Deutsch und Englisch nutzen WPC1252. UTF-8 ist unten für neuere TM-m30-Firmware optional.",
                ru: "Русский язык автоматически включает PC866 (кириллица) для термопечати; немецкий и английский используют WPC1252. UTF-8 доступен ниже для новых прошивок TM-m30.",
                language: lang
            ))
        }
    }

    private func paperSection(settings: Binding<PrinterSettings>) -> some View {
        let width = settings.wrappedValue.paperWidth
        return Section {
            Picker(
                L10n.pick(
                    en: "Paper Width",
                    de: "Papierbreite",
                    ru: "Ширина бумаги",
                    language: lang
                ),
                selection: settings.paperWidth
            ) {
                ForEach(PaperWidth.allCases) { option in
                    Text(option.displayName(for: lang))
                        .tag(option)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text(L10n.pick(
                    en: "Printable Columns (Font A)",
                    de: "Druckbare Spalten (Font A)",
                    ru: "Символов в строке (Font A)",
                    language: lang
                ))
                .foregroundStyle(.secondary)
                Spacer()
                Text(L10n.pick(
                    en: "\(width.charactersPerLineFontA) chars",
                    de: "\(width.charactersPerLineFontA) Zeichen",
                    ru: "\(width.charactersPerLineFontA) симв.",
                    language: lang
                ))
                .monospacedDigit()
            }
            .font(.footnote)

            let ruByteUnit = (2...4).contains(width.byteWidth % 10) && !(12...14).contains(width.byteWidth % 100) ? "байта" : "байт"
            HStack {
                Text(L10n.pick(
                    en: "Raster Row Bytes",
                    de: "Bytes pro Rasterzeile",
                    ru: "Байт в строке растра",
                    language: lang
                ))
                .foregroundStyle(.secondary)
                Spacer()
                Text(L10n.pick(
                    en: "\(width.byteWidth) bytes (\(width.dotWidth) dots)",
                    de: "\(width.byteWidth) Bytes (\(width.dotWidth) Punkte)",
                    ru: "\(width.byteWidth) \(ruByteUnit) (\(width.dotWidth) точек)",
                    language: lang
                ))
                .monospacedDigit()
            }
            .font(.footnote)
        } header: {
            Text(L10n.pick(
                en: "Paper Roll",
                de: "Papierrolle",
                ru: "Рулон бумаги",
                language: lang
            ))
        } footer: {
            Text(L10n.pick(
                en: "Select 80mm / 576 dots for standard TM-m30 rolls or 58mm / 420 dots when using the roll paper guide.",
                de: "Wähle 80 mm / 576 Punkte für Standard-TM-m30-Rollen oder 58 mm / 420 Punkte mit eingesetzter Papierführung.",
                ru: "Выберите 80 мм / 576 точек для стандартных рулонов TM-m30 или 58 мм / 420 точек при использовании ограничителя.",
                language: lang
            ))
        }
    }

    private func cutterSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Toggle(
                L10n.pick(
                    en: "Auto-Cut After Printing",
                    de: "Nach dem Drucken abschneiden",
                    ru: "Автоотрез после печати",
                    language: lang
                ),
                isOn: settings.autoCut
            )
            .tint(.blue)

            Picker(
                L10n.pick(
                    en: "Cut Mode",
                    de: "Schnittmodus",
                    ru: "Режим отреза",
                    language: lang
                ),
                selection: settings.cutMode
            ) {
                ForEach(CutMode.allCases) { mode in
                    Text(mode.displayName(for: lang))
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
                    Text(L10n.pick(
                        en: "Extra Feed Lines Before Cut",
                        de: "Zusätzlicher Vorschub vor Schnitt",
                        ru: "Доп. подача строк до отреза",
                        language: lang
                    ))
                    Spacer()
                    Text("\(settings.wrappedValue.extraFeedLinesBeforeCut)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text(L10n.pick(
                en: "Auto-Cutter",
                de: "Papierschneider",
                ru: "Автоотрезчик",
                language: lang
            ))
        } footer: {
            Text(L10n.pick(
                en: "Partial cut leaves a small paper tab so receipts don't fall to the floor.",
                de: "Ein Teilschnitt lässt einen kleinen Papiersteg stehen, damit Bons nicht herunterfallen.",
                ru: "Частичный отрез оставляет небольшой перешеек бумаги, чтобы чек не падал на пол.",
                language: lang
            ))
        }
    }

    private func imagingAndEncodingSection(settings: Binding<PrinterSettings>) -> some View {
        let gammaText = String(format: "%.2f", settings.wrappedValue.printDarkness.gammaValue)
        return Section {
            Picker(
                L10n.pick(
                    en: "Default Dithering",
                    de: "Standard-Rasterung",
                    ru: "Дизеринг по умолчанию",
                    language: lang
                ),
                selection: settings.defaultDithering
            ) {
                ForEach(DitheringAlgorithm.allCases) { algorithm in
                    Text(algorithm.displayName(for: lang))
                        .tag(algorithm)
                }
            }

            Text(ditheringDescription(for: settings.wrappedValue.defaultDithering, language: lang))
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker(
                L10n.pick(
                    en: "Print Darkness",
                    de: "Druckdichte",
                    ru: "Плотность печати",
                    language: lang
                ),
                selection: settings.printDarkness
            ) {
                ForEach(PrintDarkness.allCases) { darkness in
                    Text(darkness.displayName(for: lang))
                        .tag(darkness)
                }
            }
            .pickerStyle(.segmented)

            Text(L10n.pick(
                en: "Adjusts thermal gamma (\(gammaText)) for photos, PDFs, and drawings.",
                de: "Passt den Gammawert (\(gammaText)) für Fotos, PDFs und Zeichnungen an.",
                ru: "Регулирует гамму термопечати (\(gammaText)) для фото, PDF и рисунков.",
                language: lang
            ))
            .font(.caption)
            .foregroundStyle(.secondary)

            Picker(
                L10n.pick(
                    en: "Code Page",
                    de: "Codepage",
                    ru: "Кодовая страница",
                    language: lang
                ),
                selection: settings.codePage
            ) {
                ForEach(ESCPOSCodePage.allCases) { page in
                    Text(page.displayName(for: lang))
                        .tag(page)
                }
            }
        } header: {
            Text(L10n.pick(
                en: "Dithering & Text Encoding",
                de: "Rasterung & Textkodierung",
                ru: "Дизеринг и кодировка",
                language: lang
            ))
        } footer: {
            Text(L10n.pick(
                en: "Russian uses PC866 (Cyrillic) and German/English use WPC1252 by default. UTF-8 uses FS ( C for modern TM-m30 firmware; PC437 and PC858 cover legacy setups.",
                de: "Russisch nutzt standardmäßig PC866 (Kyrillisch), Deutsch/Englisch WPC1252. UTF-8 verwendet FS ( C für moderne TM-m30-Firmware; PC437 und PC858 sind für ältere Geräte.",
                ru: "По умолчанию русский использует PC866 (кириллица), немецкий и английский — WPC1252. UTF-8 применяет FS ( C для новых прошивок TM-m30, а PC437 и PC858 — для старых.",
                language: lang
            ))
        }
    }

    private func cashDrawerSection(settings: Binding<PrinterSettings>) -> some View {
        Section {
            Toggle(
                L10n.pick(
                    en: "Enable Cash Drawer Kick",
                    de: "Kassenschublade aktivieren",
                    ru: "Открытие денежного ящика",
                    language: lang
                ),
                isOn: settings.cashDrawerEnabled
            )
            .tint(.blue)

            Picker(
                L10n.pick(
                    en: "Drawer Pin",
                    de: "Schubladen-Pin",
                    ru: "Контакт ящика",
                    language: lang
                ),
                selection: settings.cashDrawerPin
            ) {
                ForEach(CashDrawerPin.allCases) { pin in
                    Text(pin.displayName(for: lang))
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
                    Text(L10n.pick(
                        en: "Kick Cash Drawer",
                        de: "Kassenschublade öffnen",
                        ru: "Открыть денежный ящик",
                        language: lang
                    ))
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
            Text(L10n.pick(
                en: "Cash Drawer (ESC p)",
                de: "Kassenschublade (ESC p)",
                ru: "Денежный ящик (ESC p)",
                language: lang
            ))
        } footer: {
            Text(L10n.pick(
                en: "Sends ESC p pulse to the DK port. Most standard cash drawers use Pin 2.",
                de: "Sendet einen ESC p-Impuls an den DK-Anschluss. Die meisten Kassenschubladen nutzen Pin 2.",
                ru: "Отправляет импульс ESC p на порт DK. Большинство денежных ящиков используют контакт 2.",
                language: lang
            ))
        }
    }

    private func shortcutsSection(settings: Binding<PrinterSettings>) -> some View {
        let noteExample = "glassprint://note?text=Hello%20TM-m30&autoprint=1"
        let qrExample = "glassprint://qr?data=https://example.com"

        return Section {
            Toggle(
                L10n.pick(
                    en: "Allow Instant Auto-Print from Links",
                    de: "Sofortdruck über Links erlauben",
                    ru: "Мгновенная печать по ссылкам",
                    language: lang
                ),
                isOn: settings.allowAutoPrintFromLinks
            )
            .tint(.blue)

            copyableLinkRow(
                title: L10n.pick(
                    en: "Quick Note Link",
                    de: "Kurznotiz-Link",
                    ru: "Ссылка заметки",
                    language: lang
                ),
                link: noteExample
            )

            copyableLinkRow(
                title: L10n.pick(
                    en: "QR Code Link",
                    de: "QR-Code-Link",
                    ru: "Ссылка QR-кода",
                    language: lang
                ),
                link: qrExample
            )
        } header: {
            Text(L10n.t(.shortcuts, lang))
        } footer: {
            Text(L10n.pick(
                en: "Apple Shortcuts run directly. Incoming glassprint:// links open a preview first unless Instant Auto-Print is enabled. Tap an example to copy.",
                de: "Apple-Kurzbefehle drucken direkt. Eingehende glassprint://-Links zeigen zuerst eine Vorschau, sofern Sofortdruck nicht aktiviert ist. Zum Kopieren antippen.",
                ru: "Команды Apple выполняются напрямую. Ссылки glassprint:// сначала открывают предпросмотр, если не включена мгновенная печать. Нажмите на пример, чтобы скопировать.",
                language: lang
            ))
        }
    }

    private func copyableLinkRow(title: String, link: String) -> some View {
        let isCopied = copiedLinkExample == link

        return Button {
            #if canImport(UIKit)
            UIPasteboard.general.string = link
            #endif
            HapticEngine.success()
            copiedLinkExample = link
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                if copiedLinkExample == link {
                    copiedLinkExample = nil
                }
            }
        } label: {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(link)
                        .font(.caption.monospaced())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 8)

                Image(systemName: isCopied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.subheadline)
                    .foregroundStyle(isCopied ? .green : .blue)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            L10n.pick(
                en: "Copy \(title): \(link)",
                de: "\(title) kopieren: \(link)",
                ru: "Скопировать \(title): \(link)",
                language: lang
            )
        )
    }

    private var maintenanceSection: some View {
        Section(L10n.pick(
            en: "Maintenance",
            de: "Wartung",
            ru: "Обслуживание",
            language: lang
        )) {
            Button {
                HapticEngine.impactMedium()
                Task {
                    await appState.printTestPage()
                }
            } label: {
                HStack {
                    Label(
                        L10n.pick(
                            en: "Print TM-m30 Test Page",
                            de: "TM-m30-Testseite drucken",
                            ru: "Тестовая страница TM-m30",
                            language: lang
                        ),
                        systemImage: "doc.text.magnifyingglass"
                    )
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
                Label(L10n.t(.feedAndCut, lang), systemImage: "scissors")
            }
            .disabled(appState.isPrinting)

            Button {
                HapticEngine.impactLight()
                appState.transitionSheet(to: .macros)
            } label: {
                Label(
                    L10n.pick(
                        en: "Quick Hardware Macros",
                        de: "Hardware-Schnellmakros",
                        ru: "Быстрые макросы",
                        language: lang
                    ),
                    systemImage: "slider.horizontal.3"
                )
            }

            Button {
                HapticEngine.impactLight()
                appState.transitionSheet(to: .history)
            } label: {
                Label(
                    L10n.pick(
                        en: "Print History",
                        de: "Druckverlauf",
                        ru: "История печати",
                        language: lang
                    ),
                    systemImage: "clock.arrow.circlepath"
                )
            }

            Button {
                HapticEngine.impactLight()
                appState.transitionSheet(to: .troubleshooter)
            } label: {
                Label(
                    L10n.pick(
                        en: "Open Troubleshooter",
                        de: "Fehlerbehebung öffnen",
                        ru: "Открыть диагностику",
                        language: lang
                    ),
                    systemImage: "wrench.and.screwdriver"
                )
            }

            Button {
                HapticEngine.impactLight()
                appState.transitionSheet(to: .setup)
            } label: {
                Label(
                    L10n.pick(
                        en: "Run Printer Setup Flow",
                        de: "Druckereinrichtung starten",
                        ru: "Запустить настройку принтера",
                        language: lang
                    ),
                    systemImage: "sparkles"
                )
            }
        }
    }

    private var aboutSection: some View {
        Section {
            aboutRow(
                label: L10n.pick(en: "App", de: "App", ru: "Приложение", language: lang),
                value: "GlassPrint"
            )
            aboutRow(
                label: L10n.pick(en: "Made by", de: "Erstellt von", ru: "Создано", language: lang),
                value: "StarGlower"
            )
            aboutRow(
                label: L10n.pick(en: "Version", de: "Version", ru: "Версия", language: lang),
                value: appVersionDisplay
            )
            if let repoURL = URL(string: "https://github.com/star-glower/GlassPrint") {
                Link(destination: repoURL) {
                    HStack {
                        Text("GitHub")
                            .foregroundStyle(.secondary)
                        Spacer()
                        HStack(spacing: 4) {
                            Text("@star-glower")
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.blue)
                    }
                    .font(.subheadline)
                }
            }
            aboutRow(
                label: L10n.pick(en: "Printer Target", de: "Zieldrucker", ru: "Целевой принтер", language: lang),
                value: "Epson TM-m30 (M335B / 112)"
            )
            aboutRow(
                label: L10n.pick(en: "Driver Stack", de: "Treiber-Stack", ru: "Стек драйверов", language: lang),
                value: L10n.pick(
                    en: "Zero Proprietary SDKs",
                    de: "Keine proprietären SDKs",
                    ru: "Без проприетарных SDK",
                    language: lang
                )
            )
            aboutRow(
                label: L10n.pick(en: "Protocol", de: "Protokoll", ru: "Протокол", language: lang),
                value: L10n.pick(
                    en: "Native ESC/POS",
                    de: "Natives ESC/POS",
                    ru: "Нативный ESC/POS",
                    language: lang
                )
            )
            aboutRow(
                label: L10n.pick(en: "Transports", de: "Verbindungen", ru: "Транспорты", language: lang),
                value: L10n.pick(
                    en: "TCP 9100 & MFi Bluetooth",
                    de: "TCP 9100 & MFi Bluetooth",
                    ru: "TCP 9100 и MFi Bluetooth",
                    language: lang
                )
            )

            Text(L10n.pick(
                en: "Made by StarGlower. GlassPrint speaks raw ESC/POS directly to the Epson TM-m30 (M335B / 112) over Wi-Fi/Ethernet TCP 9100 and MFi External Accessory (com.epson.escpos) with zero proprietary SDKs.",
                de: "Erstellt von StarGlower. GlassPrint spricht natives ESC/POS direkt mit dem Epson TM-m30 (M335B / 112) über WLAN/Ethernet TCP 9100 und MFi External Accessory (com.epson.escpos) – ganz ohne proprietäre SDKs.",
                ru: "Создано StarGlower. GlassPrint общается напрямую с Epson TM-m30 (M335B / 112) по чистому ESC/POS через Wi-Fi/Ethernet TCP 9100 и MFi External Accessory (com.epson.escpos) без проприетарных SDK.",
                language: lang
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.vertical, 2)
        } header: {
            Text(L10n.pick(en: "About", de: "Über", ru: "О приложении", language: lang))
        }
    }

    // MARK: - Helpers

    private var appVersionDisplay: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (short, build) {
        case let (s?, b?) where !s.isEmpty && !b.isEmpty:
            return "\(s) (\(b))"
        case let (s?, _) where !s.isEmpty:
            return s
        default:
            return "2.2.0"
        }
    }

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

    private func ditheringDescription(for algorithm: DitheringAlgorithm, language: AppLanguage) -> String {
        switch algorithm {
        case .atkinson:
            return L10n.pick(
                en: "Atkinson preserves crisp high-contrast detail ideal for thermal receipts and portraits.",
                de: "Atkinson erhält scharfe, kontrastreiche Details – ideal für Thermobelege und Porträts.",
                ru: "Аткинсон сохраняет чёткие контрастные детали — идеально для чеков и портретов.",
                language: language
            )
        case .floydSteinberg:
            return L10n.pick(
                en: "Floyd-Steinberg diffuses full quantization error for smooth tonal gradients.",
                de: "Floyd-Steinberg verteilt den vollen Quantisierungsfehler für weiche Tonwertverläufe.",
                ru: "Флойд–Стейнберг распределяет полную ошибку квантования для плавных градиентов.",
                language: language
            )
        case .bayer4x4:
            return L10n.pick(
                en: "Bayer 4×4 applies an ordered halftone pattern great for retro graphics and stylized shading.",
                de: "Bayer 4×4 nutzt ein geordnetes Halbtonraster – ideal für Retro-Grafiken und stilisierte Schatten.",
                ru: "Байер 4×4 создаёт упорядоченный полутоновой растр — отлично для ретро-графики и стилизации.",
                language: language
            )
        case .sierraLite:
            return L10n.pick(
                en: "Sierra Lite delivers fast, balanced error diffusion with reduced grain.",
                de: "Sierra Lite liefert eine schnelle, ausgewogene Fehlerdiffusion mit geringerem Rauschen.",
                ru: "Sierra Lite обеспечивает быструю сбалансированную диффузию ошибок с меньшим зерном.",
                language: language
            )
        case .threshold:
            return L10n.pick(
                en: "Threshold produces sharp solid black/white output best for logos, diagrams, and text.",
                de: "Schwellenwert erzeugt harte Schwarz-Weiß-Konturen – optimal für Logos, Diagramme und Text.",
                ru: "Порог даёт резкий чёрно-белый контур — лучше всего для логотипов, схем и текста.",
                language: language
            )
        }
    }
}
