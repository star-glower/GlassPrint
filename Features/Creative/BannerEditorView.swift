import SwiftUI
import UIKit

public struct BannerEditorView: View {
    @Environment(\.appLanguage) private var lang
    @Binding private var document: BannerDocument
    private let paperWidth: PaperWidth
    @Binding private var bitmapPreview: UIImage?
    private let onSavePreset: (() -> Void)?

    @FocusState private var focusedField: Field?
    @State private var isRendering = false

    private enum Field: Hashable {
        case text
        case subtitle
    }

    private struct BannerPreset: Identifiable {
        let id: String
        let textEN: String
        let textDE: String
        let textRU: String
        let subtitleEN: String
        let subtitleDE: String
        let subtitleRU: String
        let decoration: BannerDecoration
        let invertColors: Bool
        let systemImage: String

        func text(for language: AppLanguage) -> String {
            L10n.pick(en: textEN, de: textDE, ru: textRU, language: language)
        }

        func subtitle(for language: AppLanguage) -> String {
            L10n.pick(en: subtitleEN, de: subtitleDE, ru: subtitleRU, language: language)
        }
    }

    private static let presets: [BannerPreset] = [
        BannerPreset(
            id: "open",
            textEN: "OPEN",
            textDE: "GEÖFFNET",
            textRU: "ОТКРЫТО",
            subtitleEN: "COME ON IN",
            subtitleDE: "KOMM REIN",
            subtitleRU: "ЗАХОДИТЕ",
            decoration: .stars,
            invertColors: false,
            systemImage: "door.left.hand.open"
        ),
        BannerPreset(
            id: "welcome",
            textEN: "WELCOME",
            textDE: "WILLKOMMEN",
            textRU: "ДОБРО ПОЖАЛОВАТЬ",
            subtitleEN: "GLAD YOU ARE HERE",
            subtitleDE: "SCHÖN, DASS DU DA BIST",
            subtitleRU: "МЫ ВАМ РАДЫ",
            decoration: .clean,
            invertColors: false,
            systemImage: "hand.wave"
        ),
        BannerPreset(
            id: "happy-birthday",
            textEN: "HAPPY BIRTHDAY",
            textDE: "ALLES GUTE",
            textRU: "С ДНЁМ РОЖДЕНИЯ",
            subtitleEN: "CELEBRATE TODAY",
            subtitleDE: "FEIERN WIR HEUTE",
            subtitleRU: "ПРАЗДНИК СЕГОДНЯ",
            decoration: .stars,
            invertColors: false,
            systemImage: "birthday.cake"
        ),
        BannerPreset(
            id: "fresh-coffee",
            textEN: "FRESH COFFEE",
            textDE: "FRISCHER KAFFEE",
            textRU: "СВЕЖИЙ КОФЕ",
            subtitleEN: "HOT & READY NOW",
            subtitleDE: "HEISS & BEREIT",
            subtitleRU: "ГОРЯЧИЙ И СВЕЖИЙ",
            decoration: .stripes,
            invertColors: false,
            systemImage: "cup.and.saucer"
        ),
        BannerPreset(
            id: "sold-out",
            textEN: "SOLD OUT",
            textDE: "AUSVERKAUFT",
            textRU: "РАСПРОДАНО",
            subtitleEN: "BACK TOMORROW",
            subtitleDE: "MORGEN WIEDER DA",
            subtitleRU: "ЖДЁМ ЗАВТРА",
            decoration: .checkered,
            invertColors: true,
            systemImage: "exclamationmark.octagon"
        ),
        BannerPreset(
            id: "wifi-inside",
            textEN: "WIFI INSIDE",
            textDE: "WLAN HIER",
            textRU: "WI-FI ЗДЕСЬ",
            subtitleEN: "ASK FOR GUEST KEY",
            subtitleDE: "GASTPASSWORT AM TRESEN",
            subtitleRU: "СПРОСИТЕ ПАРОЛЬ",
            decoration: .arrows,
            invertColors: false,
            systemImage: "wifi"
        )
    ]

    private struct RecomputeKey: Equatable {
        let document: BannerDocument
        let paperWidth: PaperWidth
    }

    private var recomputeKey: RecomputeKey {
        RecomputeKey(document: document, paperWidth: paperWidth)
    }

    public init(
        document: Binding<BannerDocument>,
        paperWidth: PaperWidth,
        bitmapPreview: Binding<UIImage?>,
        onSavePreset: (() -> Void)? = nil
    ) {
        self._document = document
        self.paperWidth = paperWidth
        self._bitmapPreview = bitmapPreview
        self.onSavePreset = onSavePreset
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            presetsCard
            copyCard
            styleCard
        }
        .task(id: recomputeKey) {
            await updatePreview()
        }
    }

    // MARK: - Quick Presets

    private var presetsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(
                    L10n.pick(
                        en: "Quick Presets",
                        de: "Schnellvorlagen",
                        ru: "Быстрые шаблоны",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                statusBadge
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.presets) { preset in
                        let presetText = preset.text(for: lang)
                        let isSelected = document.text.trimmingCharacters(in: .whitespacesAndNewlines)
                            .caseInsensitiveCompare(presetText) == .orderedSame
                        Button {
                            applyPreset(preset)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: preset.systemImage)
                                    .font(.caption.weight(.semibold))
                                Text(presetText)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(
                                        isSelected
                                            ? Color.accentColor.opacity(0.14)
                                            : Color(.tertiarySystemFill)
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                                        lineWidth: isSelected ? 1.25 : 0.75
                                    )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Apply \(presetText) banner preset",
                                de: "Banner-Vorlage \(presetText) anwenden",
                                ru: "Применить шаблон баннера \(presetText)",
                                language: lang
                            )
                        )
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    @ViewBuilder
    private var statusBadge: some View {
        if document.orientation == .stacked {
            let cols = paperWidth.charactersPerLineFontA
            Text(
                L10n.pick(
                    en: "Stacked · \(cols) cols",
                    de: "Gestapelt · \(cols) Sp.",
                    ru: "В столбик · \(cols) симв.",
                    language: lang
                )
            )
            .font(.caption2.monospacedDigit().weight(.medium))
            .foregroundStyle(.secondary)
        } else if isRendering {
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                Text(
                    L10n.pick(
                        en: "Rendering",
                        de: "Wird gerendert",
                        ru: "Рендеринг",
                        language: lang
                    )
                )
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            }
        } else if let preview = bitmapPreview {
            let w = Int(preview.size.width)
            let h = Int(preview.size.height)
            Text(
                L10n.pick(
                    en: "\(w)×\(h) dots",
                    de: "\(w)×\(h) Punkte",
                    ru: "\(w)×\(h) точек",
                    language: lang
                )
            )
            .font(.caption2.monospacedDigit().weight(.medium))
            .foregroundStyle(.secondary)
        } else {
            let mm = paperWidth.millimeterWidth
            let dots = paperWidth.dotWidth
            Text(
                L10n.pick(
                    en: "\(mm)mm · \(dots) dots",
                    de: "\(mm)mm · \(dots) Punkte",
                    ru: "\(mm)мм · \(dots) точек",
                    language: lang
                )
            )
            .font(.caption2.monospacedDigit().weight(.medium))
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Banner Text & Subtitle

    private var copyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(
                    L10n.pick(
                        en: "Banner Text",
                        de: "Bannertext",
                        ru: "Текст баннера",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                if let onSavePreset {
                    Button {
                        HapticEngine.impactLight()
                        onSavePreset()
                    } label: {
                        Label(L10n.t(.savePreset, lang), systemImage: "bookmark.badge.plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(Color.accentColor.opacity(0.14))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.accentColor.opacity(0.26), lineWidth: 1)
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if focusedField != nil {
                    Button(L10n.t(.done, lang)) {
                        focusedField = nil
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(
                    L10n.pick(
                        en: "Headline",
                        de: "Überschrift",
                        ru: "Заголовок",
                        language: lang
                    )
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

                HStack(spacing: 8) {
                    TextField(
                        L10n.pick(
                            en: "OPEN, WELCOME, HAPPY BIRTHDAY...",
                            de: "GEÖFFNET, WILLKOMMEN, ALLES GUTE...",
                            ru: "ОТКРЫТО, ДОБРО ПОЖАЛОВАТЬ...",
                            language: lang
                        ),
                        text: $document.text
                    )
                    .textFieldStyle(.plain)
                    .font(.body.weight(.semibold))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .text)
                    .submitLabel(.next)
                    .onSubmit {
                        focusedField = .subtitle
                    }

                    if !document.text.isEmpty {
                        Button {
                            HapticEngine.impactLight()
                            document.text = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Clear banner text",
                                de: "Bannertext löschen",
                                ru: "Очистить текст баннера",
                                language: lang
                            )
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(fieldBackground(isFocused: focusedField == .text))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(
                    L10n.pick(
                        en: "Subtitle",
                        de: "Untertitel",
                        ru: "Подзаголовок",
                        language: lang
                    )
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

                HStack(spacing: 8) {
                    TextField(
                        L10n.pick(
                            en: "Optional tagline below banner",
                            de: "Optionale Zeile unter dem Banner",
                            ru: "Необязательная строка под баннером",
                            language: lang
                        ),
                        text: $document.subtitle
                    )
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .subtitle)
                    .submitLabel(.done)
                    .onSubmit {
                        focusedField = nil
                    }

                    if !document.subtitle.isEmpty {
                        Button {
                            HapticEngine.impactLight()
                            document.subtitle = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Clear subtitle",
                                de: "Untertitel löschen",
                                ru: "Очистить подзаголовок",
                                language: lang
                            )
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(fieldBackground(isFocused: focusedField == .subtitle))
            }

            let trimmedCount = document.text.trimmingCharacters(in: .whitespacesAndNewlines).count
            let isLongSideways = trimmedCount > 24 && document.orientation == .sideways
            Text(
                isLongSideways
                    ? L10n.pick(
                        en: "\(trimmedCount) chars · Sideways length is capped to keep printing crisp and fast.",
                        de: "\(trimmedCount) Zeichen · Querformat-Länge wird für schnellen, scharfen Druck begrenzt.",
                        ru: "\(trimmedCount) симв. · Длина в горизонтальном режиме ограничена для быстрой и чёткой печати.",
                        language: lang
                    )
                    : characterCountLabel(trimmedCount)
            )
            .font(.caption2.monospacedDigit())
            .foregroundStyle(isLongSideways ? .orange : .secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Orientation, Decoration & Inversion

    private var styleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(
                    L10n.pick(
                        en: "Orientation",
                        de: "Ausrichtung",
                        ru: "Ориентация",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))

                Picker(
                    L10n.pick(
                        en: "Orientation",
                        de: "Ausrichtung",
                        ru: "Ориентация",
                        language: lang
                    ),
                    selection: $document.orientation
                ) {
                    ForEach(BannerOrientation.allCases) { orientation in
                        Text(orientation.displayName(for: lang))
                            .tag(orientation)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: document.orientation) { _, _ in
                    HapticEngine.impactLight()
                }

                Text(orientationHint(for: document.orientation))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text(
                    L10n.pick(
                        en: "Decoration",
                        de: "Verzierung",
                        ru: "Оформление",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(BannerDecoration.allCases) { decoration in
                            let isSelected = document.decoration == decoration
                            Button {
                                guard document.decoration != decoration else { return }
                                HapticEngine.impactLight()
                                document.decoration = decoration
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: decorationIcon(for: decoration))
                                        .font(.caption.weight(.semibold))
                                    Text(decoration.displayName(for: lang))
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? Color.white : .primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? Color.accentColor : Color(.tertiarySystemFill))
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            isSelected ? Color.clear : Color.primary.opacity(0.08),
                                            lineWidth: 0.75
                                        )
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Divider()

            Toggle(isOn: $document.invertColors) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(
                        L10n.pick(
                            en: "Invert Colors",
                            de: "Farben invertieren",
                            ru: "Инвертировать цвета",
                            language: lang
                        ),
                        systemImage: "circle.righthalf.filled"
                    )
                    .font(.subheadline.weight(.medium))
                    Text(
                        L10n.pick(
                            en: "White on Black thermal ribbon style.",
                            de: "Weiß auf Schwarz im Thermodruck-Stil.",
                            ru: "Белый текст на чёрном фоне.",
                            language: lang
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .tint(.accentColor)
            .onChange(of: document.invertColors) { _, _ in
                HapticEngine.impactLight()
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Surfaces

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.tertiarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    private func fieldBackground(isFocused: Bool) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color(.tertiarySystemFill))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isFocused ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                        lineWidth: isFocused ? 1.25 : 0.75
                    )
            )
    }

    // MARK: - Helpers & Rendering

    private func applyPreset(_ preset: BannerPreset) {
        HapticEngine.impactLight()
        focusedField = nil
        document.text = preset.text(for: lang)
        document.subtitle = preset.subtitle(for: lang)
        document.decoration = preset.decoration
        document.invertColors = preset.invertColors
    }

    private func characterCountLabel(_ count: Int) -> String {
        switch lang {
        case .english:
            return "\(count) \(count == 1 ? "character" : "characters")"
        case .german:
            return "\(count) Zeichen"
        case .russian:
            let mod100 = count % 100
            let mod10 = count % 10
            let noun: String
            if mod100 >= 11 && mod100 <= 14 {
                noun = "символов"
            } else if mod10 == 1 {
                noun = "символ"
            } else if mod10 >= 2 && mod10 <= 4 {
                noun = "символа"
            } else {
                noun = "символов"
            }
            return "\(count) \(noun)"
        }
    }

    private func orientationHint(for orientation: BannerOrientation) -> String {
        switch orientation {
        case .sideways:
            L10n.pick(
                en: "Rotates giant pixel-crisp lettering 90° to fill the full \(paperWidth.millimeterWidth)mm thermal roll width.",
                de: "Dreht große, gestochen scharfe Schrift um 90° über die volle \(paperWidth.millimeterWidth)mm-Rollenbreite.",
                ru: "Поворачивает крупный чёткий текст на 90° на всю ширину ленты \(paperWidth.millimeterWidth) мм.",
                language: lang
            )
        case .stacked:
            L10n.pick(
                en: "Prints oversized vertical poster lines using native scaled thermal typography.",
                de: "Druckt übergroße vertikale Posterzeilen mit nativ skalierter Thermoschrift.",
                ru: "Печатает крупные вертикальные строки плаката штатным масштабированием термопринтера.",
                language: lang
            )
        }
    }

    private func decorationIcon(for decoration: BannerDecoration) -> String {
        switch decoration {
        case .clean: "rectangle"
        case .stars: "sparkles"
        case .stripes: "line.3.horizontal"
        case .checkered: "checkerboard.rectangle"
        case .arrows: "chevron.right.2"
        }
    }

    private func updatePreview() async {
        guard document.orientation == .sideways else {
            bitmapPreview = nil
            isRendering = false
            return
        }

        let snapshot = document
        let width = paperWidth
        let shouldDebounce = bitmapPreview != nil

        isRendering = true

        if shouldDebounce {
            do {
                try await Task.sleep(for: .milliseconds(80))
            } catch {
                return
            }
        }

        guard !Task.isCancelled else { return }

        let renderedImage = await Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return nil as UIImage? }
            let bitmap = ThermalBannerEngine.renderSidewaysBitmap(
                document: snapshot,
                paperWidth: width
            )
            guard !Task.isCancelled else { return nil as UIImage? }
            return UIImageRasterBridge.makePreviewImage(from: bitmap)
        }.value

        guard !Task.isCancelled,
              document == snapshot,
              paperWidth == width else {
            return
        }

        bitmapPreview = renderedImage
        isRendering = false
    }
}
