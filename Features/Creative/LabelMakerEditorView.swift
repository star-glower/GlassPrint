import SwiftUI

/// Composer view for printable thermal labels (storage boxes, fridge/jar expiry, event badges, and tear-off tickets).
public struct LabelMakerEditorView: View {
    @Environment(\.appLanguage) private var lang
    @Binding private var document: ThermalLabelDocument
    private let paperWidth: PaperWidth
    private let onSavePreset: (() -> Void)?

    @FocusState private var focusedField: Field?

    private static let shelfLifeQuickDays: [Int] = [3, 7, 14, 30]
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private enum Field: Hashable {
        case boxCode
        case boxCategory
        case boxItems
        case itemName
        case allergens
        case badgeFullName
        case badgeRole
        case badgeOrg
        case badgeHandle
        case badgeQRPayload
        case ticketEventTitle
        case ticketDateText
        case ticketVenueOrSeat
        case ticketSerialPrefix
    }

    public init(
        document: Binding<ThermalLabelDocument>,
        paperWidth: PaperWidth,
        onSavePreset: (() -> Void)? = nil
    ) {
        self._document = document
        self.paperWidth = paperWidth
        self.onSavePreset = onSavePreset
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerAndKindCard

            switch document.kind {
            case .storageBox:
                storageBoxCard
            case .fridgeExpiry:
                fridgeExpiryCard
            case .nameBadge:
                nameBadgeCard
            case .tearOffTicket:
                tearOffTicketCard
            }
        }
    }

    // MARK: - Header & Label Kind Picker

    private var headerAndKindCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        L10n.pick(
                            en: "Label Type",
                            de: "Etikettentyp",
                            ru: "Тип этикетки",
                            language: lang
                        )
                    )
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                    Text(paperSpecCaption)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if let onSavePreset {
                    let saveTitle = L10n.t(.savePreset, lang)
                    Button {
                        HapticEngine.impactLight()
                        focusedField = nil
                        onSavePreset()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bookmark.badge.plus")
                                .font(.caption.weight(.semibold))
                            Text(saveTitle)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(Color.accentColor.opacity(0.14))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1)
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel(saveTitle)
                    .accessibilityHint(
                        L10n.pick(
                            en: "Saves the current label configuration as a reusable preset",
                            de: "Speichert die aktuelle Etikettenkonfiguration als Vorlage",
                            ru: "Сохраняет текущие настройки этикетки как шаблон",
                            language: lang
                        )
                    )
                }
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ThermalLabelKind.allCases) { kind in
                            kindChip(for: kind)
                                .id(kind)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onChange(of: document.kind) { _, newKind in
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(newKind, anchor: .center)
                    }
                }
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private func kindChip(for kind: ThermalLabelKind) -> some View {
        let isSelected = document.kind == kind
        let title = kind.displayName(for: lang)

        return Button {
            guard document.kind != kind else { return }
            HapticEngine.impactLight()
            focusedField = nil
            document.kind = kind
        } label: {
            HStack(spacing: 6) {
                Image(systemName: kind.systemImage)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemFill))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.08),
                        lineWidth: isSelected ? 1.4 : 0.75
                    )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Storage Box QR Tag

    private var storageBoxCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                L10n.pick(
                    en: "Storage Box QR Tag",
                    de: "Lagerbox-QR-Etikett",
                    ru: "QR-ярлык для коробки",
                    language: lang
                ),
                systemImage: "shippingbox"
            )

            labeledTextField(
                title: L10n.pick(en: "Box Code", de: "Boxcode", ru: "Код коробки", language: lang),
                placeholder: L10n.pick(en: "BOX-01", de: "BOX-01", ru: "КОР-01", language: lang),
                text: $document.boxCode,
                field: .boxCode,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear box code",
                    de: "Boxcode löschen",
                    ru: "Очистить код коробки",
                    language: lang
                ),
                autocapitalization: .characters,
                disableAutocorrection: true,
                submitLabel: .next,
                onSubmit: { focusedField = .boxCategory }
            )

            labeledTextField(
                title: L10n.pick(en: "Category", de: "Kategorie", ru: "Категория", language: lang),
                placeholder: L10n.pick(en: "Kitchen, Garage, Office...", de: "Küche, Keller, Büro...", ru: "Кухня, Гараж, Офис...", language: lang),
                text: $document.boxCategory,
                field: .boxCategory,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear box category",
                    de: "Kategorie löschen",
                    ru: "Очистить категорию",
                    language: lang
                ),
                autocapitalization: .words,
                submitLabel: .next,
                onSubmit: { focusedField = .boxItems }
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(
                        L10n.pick(
                            en: "Contents (one item per line)",
                            de: "Inhalt (ein Eintrag pro Zeile)",
                            ru: "Содержимое (по строке на предмет)",
                            language: lang
                        )
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                    Spacer()

                    if !document.boxItems.isEmpty {
                        Button {
                            HapticEngine.impactLight()
                            document.boxItems = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Clear box contents",
                                de: "Boxinhalt löschen",
                                ru: "Очистить содержимое коробки",
                                language: lang
                            )
                        )
                    }
                }

                TextField(
                    L10n.pick(
                        en: "Plates\nGlasses\nCoffee mugs",
                        de: "Teller\nGläser\nKaffeetassen",
                        ru: "Тарелки\nСтаканы\nКружки",
                        language: lang
                    ),
                    text: $document.boxItems,
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.subheadline)
                .lineLimit(3...6)
                .focused($focusedField, equals: .boxItems)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(fieldBackground(isFocused: focusedField == .boxItems))
            }

            Divider()

            VStack(spacing: 10) {
                Toggle(isOn: $document.isFragile) {
                    Label(
                        L10n.pick(en: "Fragile", de: "Zerbrechlich", ru: "Хрупкое", language: lang),
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.subheadline.weight(.medium))
                }
                .tint(.accentColor)
                .onChange(of: document.isFragile) { _, _ in
                    HapticEngine.impactLight()
                }

                Toggle(isOn: $document.isThisSideUp) {
                    Label(
                        L10n.pick(en: "This Side Up", de: "Diese Seite oben", ru: "Верх здесь", language: lang),
                        systemImage: "arrow.up.square"
                    )
                    .font(.subheadline.weight(.medium))
                }
                .tint(.accentColor)
                .onChange(of: document.isThisSideUp) { _, _ in
                    HapticEngine.impactLight()
                }

                Toggle(isOn: $document.boxIncludeQR) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(
                            L10n.pick(en: "Include QR Code", de: "QR-Code einbinden", ru: "Добавить QR-код", language: lang),
                            systemImage: "qrcode"
                        )
                        .font(.subheadline.weight(.medium))
                        Text(
                            L10n.pick(
                                en: "Encodes box code, category, and item list.",
                                de: "Codiert Boxcode, Kategorie und Inhaltsliste.",
                                ru: "Кодирует код, категорию и список вещей.",
                                language: lang
                            )
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
                .tint(.accentColor)
                .onChange(of: document.boxIncludeQR) { _, _ in
                    HapticEngine.impactLight()
                }
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Fridge / Jar Expiry

    private var fridgeExpiryCard: some View {
        let bestByText = ThermalLabelEngine.formatDate(
            ThermalLabelEngine.bestByDate(
                from: document.prepDate,
                shelfLifeDays: document.shelfLifeDays
            ),
            language: lang
        )
        let bestByTitle = L10n.pick(
            en: "Best By",
            de: "MHD bis",
            ru: "ГОДЕН ДО",
            language: lang
        )
        let storageTitle = L10n.pick(
            en: "Storage",
            de: "Lagerung",
            ru: "Хранение",
            language: lang
        )

        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                L10n.pick(
                    en: "Fridge & Jar Expiry",
                    de: "Kühlschrank & Haltbarkeit",
                    ru: "Срок годности",
                    language: lang
                ),
                systemImage: "calendar.badge.clock"
            )

            labeledTextField(
                title: L10n.pick(en: "Item Name", de: "Bezeichnung", ru: "Название", language: lang),
                placeholder: L10n.pick(
                    en: "Homemade Tomato Sauce",
                    de: "Hausgemachte Tomatensoße",
                    ru: "Домашний томатный соус",
                    language: lang
                ),
                text: $document.itemName,
                field: .itemName,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear item name",
                    de: "Bezeichnung löschen",
                    ru: "Очистить название",
                    language: lang
                ),
                autocapitalization: .sentences,
                submitLabel: .next,
                onSubmit: { focusedField = .allergens }
            )

            HStack {
                Label(
                    L10n.pick(en: "Prep Date", de: "Abgefüllt am", ru: "Дата приготовления", language: lang),
                    systemImage: "calendar"
                )
                .font(.subheadline.weight(.medium))

                Spacer(minLength: 8)

                DatePicker(
                    L10n.pick(en: "Prep Date", de: "Abgefüllt am", ru: "Дата приготовления", language: lang),
                    selection: $document.prepDate,
                    displayedComponents: [.date]
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.timeZone, TimeZone(secondsFromGMT: 0) ?? .current)
                .onChange(of: document.prepDate) { _, _ in
                    HapticEngine.impactLight()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(fieldBackground(isFocused: false))

            VStack(alignment: .leading, spacing: 8) {
                Text(
                    L10n.pick(en: "Shelf Life", de: "Haltbarkeit", ru: "Срок хранения", language: lang)
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

                HStack(spacing: 8) {
                    ForEach(Self.shelfLifeQuickDays, id: \.self) { days in
                        let isSelected = document.shelfLifeDays == days
                        let chipTitle = shelfLifePresetLabel(days: days)
                        Button {
                            HapticEngine.impactLight()
                            document.shelfLifeDays = days
                        } label: {
                            Text(chipTitle)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(isSelected ? Color.white : .primary)
                                .frame(maxWidth: .infinity)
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
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Set shelf life to \(days) days",
                                de: "Haltbarkeit auf \(days) Tage setzen",
                                ru: "Установить срок хранения \(formattedDays(days))",
                                language: lang
                            )
                        )
                    }
                }

                Stepper(value: $document.shelfLifeDays, in: 0...365) {
                    HStack {
                        Text(
                            L10n.pick(en: "Custom duration", de: "Eigene Dauer", ru: "Свой срок", language: lang)
                        )
                        .font(.subheadline)
                        Spacer()
                        Text(formattedDays(document.shelfLifeDays))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: document.shelfLifeDays) { _, _ in
                    HapticEngine.impactLight()
                }
            }

            HStack {
                Text(bestByTitle)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .textCase(.uppercase)

                Spacer()

                Text(bestByText)
                    .font(.headline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 1)
            )
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(bestByTitle): \(bestByText)")

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text(storageTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Picker(storageTitle, selection: $document.storageCondition) {
                    ForEach(StorageCondition.allCases) { condition in
                        Text(condition.displayName(for: lang))
                            .tag(condition)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: document.storageCondition) { _, _ in
                    HapticEngine.impactLight()
                }
            }

            labeledTextField(
                title: L10n.pick(en: "Allergens (Optional)", de: "Allergene (optional)", ru: "Аллергены (необязательно)", language: lang),
                placeholder: L10n.pick(
                    en: "e.g. Nuts, dairy, gluten",
                    de: "z. B. Nüsse, Milch, Gluten",
                    ru: "напр. орехи, молоко, глютен",
                    language: lang
                ),
                text: $document.allergens,
                field: .allergens,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear allergens",
                    de: "Allergene löschen",
                    ru: "Очистить аллергены",
                    language: lang
                ),
                autocapitalization: .sentences,
                submitLabel: .done,
                onSubmit: { focusedField = nil }
            )
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Event Name Badge

    private var nameBadgeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                L10n.pick(
                    en: "Event Name Badge",
                    de: "Namensschild",
                    ru: "Бейдж участника",
                    language: lang
                ),
                systemImage: "person.text.rectangle"
            )

            labeledTextField(
                title: L10n.pick(en: "Full Name", de: "Vollständiger Name", ru: "Имя и фамилия", language: lang),
                placeholder: L10n.pick(en: "Alex Rivera", de: "Lukas Weber", ru: "Анна Соколова", language: lang),
                text: $document.badgeFullName,
                field: .badgeFullName,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear full name",
                    de: "Namen löschen",
                    ru: "Очистить имя",
                    language: lang
                ),
                autocapitalization: .words,
                submitLabel: .next,
                onSubmit: { focusedField = .badgeRole }
            )

            labeledTextField(
                title: L10n.pick(en: "Role / Title", de: "Rolle / Funktion", ru: "Роль / должность", language: lang),
                placeholder: L10n.pick(en: "Speaker, Guest, Staff", de: "Referent, Gast, Team", ru: "Спикер, Гость, Команда", language: lang),
                text: $document.badgeRole,
                field: .badgeRole,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear role",
                    de: "Rolle löschen",
                    ru: "Очистить роль",
                    language: lang
                ),
                autocapitalization: .words,
                submitLabel: .next,
                onSubmit: { focusedField = .badgeOrg }
            )

            labeledTextField(
                title: L10n.pick(en: "Organization / Event", de: "Organisation / Event", ru: "Компания / событие", language: lang),
                placeholder: L10n.pick(en: "GlassPrint Conf", de: "GlassPrint Konferenz", ru: "Конференция GlassPrint", language: lang),
                text: $document.badgeOrg,
                field: .badgeOrg,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear organization",
                    de: "Organisation löschen",
                    ru: "Очистить организацию",
                    language: lang
                ),
                autocapitalization: .words,
                submitLabel: .next,
                onSubmit: { focusedField = .badgeHandle }
            )

            labeledTextField(
                title: L10n.pick(en: "Handle / Contact", de: "Handle / Kontakt", ru: "Ник / контакт", language: lang),
                placeholder: L10n.pick(en: "@alexrivera", de: "@lukasweber", ru: "@annasokolova", language: lang),
                text: $document.badgeHandle,
                field: .badgeHandle,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear handle",
                    de: "Handle löschen",
                    ru: "Очистить контакт",
                    language: lang
                ),
                autocapitalization: .never,
                disableAutocorrection: true,
                submitLabel: .next,
                onSubmit: { focusedField = .badgeQRPayload }
            )

            VStack(alignment: .leading, spacing: 4) {
                labeledTextField(
                    title: L10n.pick(en: "QR Payload (Optional)", de: "QR-Inhalt (optional)", ru: "Данные QR (необязательно)", language: lang),
                    placeholder: "https://glassprint.app",
                    text: $document.badgeQRPayload,
                    field: .badgeQRPayload,
                    clearAccessibilityLabel: L10n.pick(
                        en: "Clear QR payload",
                        de: "QR-Inhalt löschen",
                        ru: "Очистить данные QR",
                        language: lang
                    ),
                    autocapitalization: .never,
                    disableAutocorrection: true,
                    keyboardType: .URL,
                    submitLabel: .done,
                    onSubmit: { focusedField = nil }
                )

                Text(
                    L10n.pick(
                        en: "Leave blank to print the badge without a QR code.",
                        de: "Leer lassen, um das Schild ohne QR-Code zu drucken.",
                        ru: "Оставьте пустым, чтобы напечатать бейдж без QR-кода.",
                        language: lang
                    )
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Serial Tear-Off Ticket

    private var tearOffTicketCard: some View {
        let countRange = ThermalLabelDocument.ticketCountRange
        let startUpperBound = max(999_999, document.ticketSerialStart)
        let firstSerial = formattedSerial(offset: 0)
        let lastSerial = formattedSerial(offset: max(0, document.ticketCount - 1))
        let rangeText = document.ticketCount <= 1 ? firstSerial : "\(firstSerial) – \(lastSerial)"

        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                L10n.pick(
                    en: "Serial Tear-Off Ticket",
                    de: "Nummeriertes Abriss-Ticket",
                    ru: "Отрывной билет с нумерацией",
                    language: lang
                ),
                systemImage: "ticket"
            )

            labeledTextField(
                title: L10n.pick(en: "Event Title", de: "Veranstaltung", ru: "Название события", language: lang),
                placeholder: L10n.pick(en: "Friday Movie Night", de: "Filmabend", ru: "Киновечер", language: lang),
                text: $document.ticketEventTitle,
                field: .ticketEventTitle,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear event title",
                    de: "Veranstaltung löschen",
                    ru: "Очистить название события",
                    language: lang
                ),
                autocapitalization: .sentences,
                submitLabel: .next,
                onSubmit: { focusedField = .ticketDateText }
            )

            labeledTextField(
                title: L10n.pick(en: "Date & Time", de: "Datum & Uhrzeit", ru: "Дата и время", language: lang),
                placeholder: L10n.pick(en: "Fri 20:00", de: "Fr 20:00", ru: "Пт 20:00", language: lang),
                text: $document.ticketDateText,
                field: .ticketDateText,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear date and time",
                    de: "Datum und Uhrzeit löschen",
                    ru: "Очистить дату и время",
                    language: lang
                ),
                autocapitalization: .sentences,
                submitLabel: .next,
                onSubmit: { focusedField = .ticketVenueOrSeat }
            )

            labeledTextField(
                title: L10n.pick(en: "Venue or Seat", de: "Ort oder Platz", ru: "Место или ряд", language: lang),
                placeholder: L10n.pick(
                    en: "Room A - General Admission",
                    de: "Saal A - Freie Platzwahl",
                    ru: "Зал А - Свободная посадка",
                    language: lang
                ),
                text: $document.ticketVenueOrSeat,
                field: .ticketVenueOrSeat,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear venue or seat",
                    de: "Ort oder Platz löschen",
                    ru: "Очистить место",
                    language: lang
                ),
                autocapitalization: .sentences,
                submitLabel: .next,
                onSubmit: { focusedField = .ticketSerialPrefix }
            )

            labeledTextField(
                title: L10n.pick(en: "Serial Prefix", de: "Nummernpräfix", ru: "Префикс номера", language: lang),
                placeholder: "GP-",
                text: $document.ticketSerialPrefix,
                field: .ticketSerialPrefix,
                clearAccessibilityLabel: L10n.pick(
                    en: "Clear serial prefix",
                    de: "Nummernpräfix löschen",
                    ru: "Очистить префикс номера",
                    language: lang
                ),
                autocapitalization: .characters,
                disableAutocorrection: true,
                submitLabel: .done,
                onSubmit: { focusedField = nil }
            )

            Divider()

            VStack(spacing: 10) {
                Stepper(value: $document.ticketSerialStart, in: 0...startUpperBound) {
                    HStack {
                        Text(
                            L10n.pick(en: "Start Number", de: "Startnummer", ru: "Начальный номер", language: lang)
                        )
                        .font(.subheadline)
                        Spacer()
                        Text(String(format: "%03d", locale: Self.posixLocale, document.ticketSerialStart))
                            .font(.subheadline.weight(.semibold).monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: document.ticketSerialStart) { _, _ in
                    HapticEngine.impactLight()
                }

                Stepper(value: $document.ticketCount, in: countRange) {
                    HStack {
                        Text(
                            L10n.pick(en: "Ticket Count", de: "Anzahl Tickets", ru: "Количество билетов", language: lang)
                        )
                        .font(.subheadline)
                        Spacer()
                        Text("\(document.ticketCount)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: document.ticketCount) { _, _ in
                    HapticEngine.impactLight()
                }

                HStack {
                    Text(
                        L10n.pick(en: "Serial Range", de: "Nummernkreis", ru: "Диапазон номеров", language: lang)
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    Spacer()
                    Text(rangeText)
                        .font(.caption.weight(.bold).monospaced())
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(fieldBackground(isFocused: false))
                .accessibilityElement(children: .combine)
                .accessibilityLabel(
                    L10n.pick(
                        en: "Serial range \(rangeText)",
                        de: "Nummernkreis \(rangeText)",
                        ru: "Диапазон номеров \(rangeText)",
                        language: lang
                    )
                )
            }

            Toggle(isOn: $document.ticketIncludeQR) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(
                        L10n.pick(en: "Include QR Code", de: "QR-Code einbinden", ru: "Добавить QR-код", language: lang),
                        systemImage: "qrcode"
                    )
                    .font(.subheadline.weight(.medium))
                    Text(
                        L10n.pick(
                            en: "Adds a unique serial QR code to each ticket.",
                            de: "Fügt jedem Ticket einen eigenen QR-Code hinzu.",
                            ru: "Добавляет уникальный QR-код на каждый билет.",
                            language: lang
                        )
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
            .tint(.accentColor)
            .onChange(of: document.ticketIncludeQR) { _, _ in
                HapticEngine.impactLight()
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Shared Components

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
            if focusedField != nil {
                Button(L10n.t(.done, lang)) {
                    focusedField = nil
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .buttonStyle(.plain)
            }
        }
    }

    private func labeledTextField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        field: Field,
        clearAccessibilityLabel: String,
        autocapitalization: TextInputAutocapitalization = .sentences,
        disableAutocorrection: Bool = false,
        keyboardType: UIKeyboardType = .default,
        submitLabel: SubmitLabel = .done,
        onSubmit: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            HStack(spacing: 8) {
                TextField(placeholder, text: text)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .textInputAutocapitalization(autocapitalization)
                    .autocorrectionDisabled(disableAutocorrection)
                    .keyboardType(keyboardType)
                    .focused($focusedField, equals: field)
                    .submitLabel(submitLabel)
                    .onSubmit(onSubmit)

                if !text.wrappedValue.isEmpty {
                    Button {
                        HapticEngine.impactLight()
                        text.wrappedValue = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(clearAccessibilityLabel)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(fieldBackground(isFocused: focusedField == field))
        }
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

    // MARK: - Formatting Helpers

    private var paperSpecCaption: String {
        let mm = paperWidth.millimeterWidth
        let cols = paperWidth.charactersPerLineFontA
        return L10n.pick(
            en: "\(mm)mm · \(cols) cols",
            de: "\(mm)mm · \(cols) Sp.",
            ru: "\(mm) мм · \(cols) симв.",
            language: lang
        )
    }

    private func shelfLifePresetLabel(days: Int) -> String {
        L10n.pick(
            en: "+\(days)d",
            de: "+\(days)T",
            ru: "+\(days) дн.",
            language: lang
        )
    }

    private func formattedDays(_ days: Int) -> String {
        switch lang {
        case .english:
            return days == 1 ? "1 day" : "\(days) days"
        case .german:
            return days == 1 ? "1 Tag" : "\(days) Tage"
        case .russian:
            let mod100 = abs(days) % 100
            let mod10 = mod100 % 10
            if (11...14).contains(mod100) {
                return "\(days) дней"
            }
            switch mod10 {
            case 1: return "\(days) день"
            case 2, 3, 4: return "\(days) дня"
            default: return "\(days) дней"
            }
        }
    }

    private func formattedSerial(offset: Int) -> String {
        let (value, overflow) = document.ticketSerialStart.addingReportingOverflow(offset)
        let resolved = overflow ? Int.max : value
        return String(format: "%@%03d", locale: Self.posixLocale, document.ticketSerialPrefix, resolved)
    }
}
