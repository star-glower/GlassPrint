import SwiftUI

public struct QRLabelEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Binding private var model: QRLabelModel
    @State private var isPasswordVisible = false

    public init(model: Binding<QRLabelModel>) {
        self._model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            kindSelectorBar
            labelCopyCard

            switch model.kind {
            case .wifi:
                wifiSectionCard
            case .url:
                urlSectionCard
            case .text:
                textSectionCard
            case .vcard:
                vcardSectionCard
            case .barcode:
                barcodeSectionCard
            }

            footerCard
        }
    }

    // MARK: - Kind Picker

    private var kindSelectorBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(L10n.pick(en: "Label Type", de: "Etikettentyp", ru: "Тип метки", language: lang))
                    .font(.subheadline.weight(.semibold))

                Spacer(minLength: 0)

                Button {
                    HapticEngine.impactLight()
                    appState.saveCurrentAsPreset()
                } label: {
                    Label(L10n.t(.savePreset, lang), systemImage: "bookmark.badge.plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(QRLabelModel.LabelKind.allCases) { kind in
                        let isSelected = model.kind == kind
                        Button {
                            guard model.kind != kind else { return }
                            HapticEngine.impactLight()
                            withAnimation(.snappy(duration: 0.2)) {
                                model.kind = kind
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: kind.systemImage)
                                    .font(.caption.weight(.semibold))
                                Text(kind.title(for: lang))
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(minHeight: 36)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.06),
                                        lineWidth: 1
                                    )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Headline & Subtitle

    private var labelCopyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.pick(en: "Label Header", de: "Etikettenkopf", ru: "Заголовок метки", language: lang))
                .font(.subheadline.weight(.semibold))

            TextField(
                L10n.pick(
                    en: "Headline (e.g. Guest Wi-Fi)",
                    de: "Überschrift (z. B. Gäste-WLAN)",
                    ru: "Заголовок (напр. Гостевой Wi-Fi)",
                    language: lang
                ),
                text: $model.headline
            )
            .textFieldStyle(.roundedBorder)

            TextField(
                L10n.pick(
                    en: "Subtitle (optional)",
                    de: "Untertitel (optional)",
                    ru: "Подзаголовок (необязательно)",
                    language: lang
                ),
                text: $model.subtitle
            )
            .textFieldStyle(.roundedBorder)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Wi-Fi Section

    private var wifiSectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(
                L10n.pick(en: "Wi-Fi Credentials", de: "WLAN-Zugangsdaten", ru: "Данные Wi-Fi", language: lang),
                systemImage: "wifi"
            )
            .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.pick(en: "Network Name (SSID)", de: "Netzwerkname (SSID)", ru: "Имя сети (SSID)", language: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField(
                    L10n.pick(en: "e.g. Studio-Guest", de: "z. B. Studio-Gast", ru: "напр. Studio-Guest", language: lang),
                    text: $model.wifiSSID
                )
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.pick(en: "Security", de: "Sicherheit", ru: "Защита", language: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Picker(
                    L10n.pick(en: "Security", de: "Sicherheit", ru: "Защита", language: lang),
                    selection: $model.wifiSecurity
                ) {
                    ForEach(WiFiSecurityType.allCases) { security in
                        Text(wifiSecurityLabel(security)).tag(security)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: model.wifiSecurity) { _, _ in
                    HapticEngine.impactLight()
                }
            }

            if model.wifiSecurity != .none {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.pick(en: "Password", de: "Passwort", ru: "Пароль", language: lang))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Group {
                            if isPasswordVisible {
                                TextField(
                                    L10n.pick(en: "Network password", de: "Netzwerkpasswort", ru: "Пароль сети", language: lang),
                                    text: $model.wifiPassword
                                )
                            } else {
                                SecureField(
                                    L10n.pick(en: "Network password", de: "Netzwerkpasswort", ru: "Пароль сети", language: lang),
                                    text: $model.wifiPassword
                                )
                            }
                        }
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                        Button {
                            HapticEngine.impactLight()
                            isPasswordVisible.toggle()
                        } label: {
                            Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                                .frame(width: 34, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color(.tertiarySystemFill))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            isPasswordVisible
                                ? L10n.pick(en: "Hide password", de: "Passwort ausblenden", ru: "Скрыть пароль", language: lang)
                                : L10n.pick(en: "Show password", de: "Passwort anzeigen", ru: "Показать пароль", language: lang)
                        )
                    }
                }
            } else {
                Text(
                    L10n.pick(
                        en: "Open networks do not include a password in the QR payload.",
                        de: "Offene Netzwerke enthalten kein Passwort im QR-Code.",
                        ru: "В открытых сетях пароль не добавляется в QR-код.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Toggle(isOn: $model.wifiHidden) {
                Text(L10n.pick(en: "Hidden Network", de: "Verstecktes Netzwerk", ru: "Скрытая сеть", language: lang))
                    .font(.subheadline)
            }
            .onChange(of: model.wifiHidden) { _, _ in
                HapticEngine.impactLight()
            }

            if !model.wifiSSID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let payload = QRAndBarcodeBuilder.wifiPayload(
                    ssid: model.wifiSSID,
                    password: model.wifiPassword,
                    security: model.wifiSecurity,
                    isHidden: model.wifiHidden
                )
                Text(payload)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(.tertiarySystemFill))
                    )
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - URL Section

    private var urlSectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                L10n.pick(en: "Link Destination", de: "Link-Ziel", ru: "Ссылка", language: lang),
                systemImage: "link"
            )
            .font(.subheadline.weight(.semibold))

            TextField("https://example.com", text: $model.textOrURL)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            sampleChipsRow(samples: [
                (L10n.pick(en: "Menu", de: "Speisekarte", ru: "Меню", language: lang), "https://example.com/menu"),
                (L10n.pick(en: "Review", de: "Bewertung", ru: "Отзыв", language: lang), "https://example.com/review"),
                ("GitHub", "https://github.com/star-glower")
            ]) { value in
                model.textOrURL = value
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Text Section

    private var textSectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                L10n.pick(en: "QR Text Payload", de: "QR-Textinhalt", ru: "Текст для QR-кода", language: lang),
                systemImage: "text.alignleft"
            )
            .font(.subheadline.weight(.semibold))

            TextField(
                L10n.pick(
                    en: "Enter message to encode...",
                    de: "Text zum Kodieren eingeben...",
                    ru: "Введите текст для кодирования...",
                    language: lang
                ),
                text: $model.textOrURL,
                axis: .vertical
            )
            .lineLimit(3...6)
            .textFieldStyle(.roundedBorder)

            sampleChipsRow(samples: [
                (
                    L10n.pick(en: "Order Ticket", de: "Bestellbon", ru: "Заказ", language: lang),
                    L10n.pick(
                        en: "ORDER #1042 • TABLE 12 • READY",
                        de: "BESTELLUNG #1042 • TISCH 12 • FERTIG",
                        ru: "ЗАКАЗ #1042 • СТОЛ 12 • ГОТОВ",
                        language: lang
                    )
                ),
                (
                    L10n.pick(en: "Asset Tag", de: "Inventar-Tag", ru: "Инв. метка", language: lang),
                    L10n.pick(
                        en: "ASSET: TM-M30-M335B-01",
                        de: "INVENTAR: TM-M30-M335B-01",
                        ru: "ИНВ.: TM-M30-M335B-01",
                        language: lang
                    )
                ),
                (
                    L10n.pick(en: "Thank You", de: "Danke", ru: "Спасибо", language: lang),
                    L10n.pick(
                        en: "Thank you for visiting!",
                        de: "Vielen Dank für Ihren Besuch!",
                        ru: "Спасибо за визит!",
                        language: lang
                    )
                )
            ]) { value in
                model.textOrURL = value
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Contact (vCard) Section

    private var vcardSectionCard: some View {
        let hasContactData = ![
            model.vcardName,
            model.vcardPhone,
            model.vcardEmail
        ].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        return VStack(alignment: .leading, spacing: 12) {
            Label(
                L10n.pick(en: "Contact Card (vCard)", de: "Visitenkarte (vCard)", ru: "Контакт (vCard)", language: lang),
                systemImage: "person.crop.square"
            )
            .font(.subheadline.weight(.semibold))

            vcardTextField(
                label: L10n.pick(en: "Full Name", de: "Vollständiger Name", ru: "Полное имя", language: lang),
                placeholder: L10n.pick(en: "e.g. Alex Rivera", de: "z. B. Alex Weber", ru: "напр. Алексей Иванов", language: lang),
                text: $model.vcardName,
                contentType: .name,
                autocapitalization: .words
            )

            vcardTextField(
                label: L10n.pick(en: "Organization", de: "Organisation", ru: "Организация", language: lang),
                placeholder: L10n.pick(
                    en: "Company or studio (optional)",
                    de: "Firma oder Studio (optional)",
                    ru: "Компания или студия (необязательно)",
                    language: lang
                ),
                text: $model.vcardOrg,
                contentType: .organizationName,
                autocapitalization: .words
            )

            vcardTextField(
                label: L10n.pick(en: "Phone", de: "Telefon", ru: "Телефон", language: lang),
                placeholder: L10n.pick(en: "+1 555-0199", de: "+49 30 123456", ru: "+7 900 123-45-67", language: lang),
                text: $model.vcardPhone,
                keyboard: .phonePad,
                contentType: .telephoneNumber,
                autocapitalization: .never,
                disableAutocorrection: true
            )

            vcardTextField(
                label: L10n.pick(en: "Email", de: "E-Mail", ru: "Эл. почта", language: lang),
                placeholder: "alex@example.com",
                text: $model.vcardEmail,
                keyboard: .emailAddress,
                contentType: .emailAddress,
                autocapitalization: .never,
                disableAutocorrection: true
            )

            vcardTextField(
                label: L10n.pick(en: "Website", de: "Webseite", ru: "Сайт", language: lang),
                placeholder: "https://example.com",
                text: $model.vcardWebsite,
                keyboard: .URL,
                contentType: .URL,
                autocapitalization: .never,
                disableAutocorrection: true
            )

            if hasContactData {
                let payload = QRAndBarcodeBuilder.vCardPayload(
                    fullName: model.vcardName,
                    organization: model.vcardOrg,
                    phone: model.vcardPhone,
                    email: model.vcardEmail,
                    website: model.vcardWebsite
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.pick(en: "vCard Preview", de: "vCard-Vorschau", ru: "Предпросмотр vCard", language: lang))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(payload)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(8)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(.tertiarySystemFill))
                        )
                }
            } else {
                Text(
                    L10n.pick(
                        en: "Enter at least a name, phone number, or email to generate a scannable contact QR code.",
                        de: "Gib mindestens einen Namen, eine Telefonnummer oder eine E-Mail ein, um einen scanbaren Kontakt-QR-Code zu erstellen.",
                        ru: "Укажите хотя бы имя, телефон или эл. почту, чтобы создать QR-код контакта.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private func vcardTextField(
        label: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default,
        contentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .sentences,
        disableAutocorrection: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .keyboardType(keyboard)
                .textContentType(contentType)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled(disableAutocorrection)
        }
    }

    // MARK: - Barcode Section

    private var barcodeSectionCard: some View {
        let validationError = currentBarcodeValidationError()

        return VStack(alignment: .leading, spacing: 12) {
            Label(
                L10n.pick(en: "1D Barcode", de: "1D-Barcode", ru: "Штрихкод 1D", language: lang),
                systemImage: "barcode"
            )
            .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.pick(en: "Symbology", de: "Symbologie", ru: "Стандарт", language: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Picker(
                    L10n.pick(en: "Symbology", de: "Symbologie", ru: "Стандарт", language: lang),
                    selection: $model.barcodeSymbology
                ) {
                    ForEach(BarcodeSymbology.allCases) { symbology in
                        Text(symbology.displayName).tag(symbology)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: model.barcodeSymbology) { _, _ in
                    HapticEngine.impactLight()
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.pick(en: "Barcode Payload", de: "Barcode-Daten", ru: "Данные штрихкода", language: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField(barcodePlaceholder(for: model.barcodeSymbology), text: $model.barcodePayload)
                    .font(.body.monospaced())
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(barcodeKeyboardType(for: model.barcodeSymbology))
                    .textInputAutocapitalization(model.barcodeSymbology == .code39 ? .characters : .never)
                    .autocorrectionDisabled()
            }

            sampleChipsRow(samples: barcodeSamples(for: model.barcodeSymbology)) { value in
                model.barcodePayload = value
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: validationError == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(validationError == nil ? .green : .orange)
                    .font(.caption)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        validationError
                            ?? L10n.pick(
                                en: "Valid \(model.barcodeSymbology.displayName) payload.",
                                de: "Gültiger \(model.barcodeSymbology.displayName)-Code.",
                                ru: "Корректный код \(model.barcodeSymbology.displayName).",
                                language: lang
                            )
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(validationError == nil ? .green : .orange)
                    Text(barcodeRuleHint(for: model.barcodeSymbology))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill((validationError == nil ? Color.green : Color.orange).opacity(0.11))
            )
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Footer

    private var footerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.pick(en: "Footer Note", de: "Fußzeile", ru: "Подпись внизу", language: lang))
                .font(.subheadline.weight(.semibold))
            TextField(
                L10n.pick(
                    en: "Optional bottom caption",
                    de: "Optionaler Text unten",
                    ru: "Необязательная строка внизу",
                    language: lang
                ),
                text: $model.footer
            )
            .textFieldStyle(.roundedBorder)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Reusable Pieces

    private func sampleChipsRow(
        samples: [(title: String, value: String)],
        onSelect: @escaping (String) -> Void
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(samples, id: \.title) { sample in
                    Button {
                        HapticEngine.impactLight()
                        onSelect(sample.value)
                    } label: {
                        Text(sample.title)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(Color(.tertiarySystemFill))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.tertiarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    // MARK: - Formatting & Validation

    private func wifiSecurityLabel(_ security: WiFiSecurityType) -> String {
        switch security {
        case .wpa: "WPA"
        case .wep: "WEP"
        case .none: L10n.pick(en: "Open", de: "Offen", ru: "Открытая", language: lang)
        }
    }

    private func barcodePlaceholder(for symbology: BarcodeSymbology) -> String {
        switch symbology {
        case .code128:
            L10n.pick(en: "e.g. GP-2026-1042", de: "z. B. GP-2026-1042", ru: "напр. GP-2026-1042", language: lang)
        case .ean13:
            L10n.pick(en: "12 or 13 digits", de: "12 oder 13 Ziffern", ru: "12 или 13 цифр", language: lang)
        case .upca:
            L10n.pick(en: "11 or 12 digits", de: "11 oder 12 Ziffern", ru: "11 или 12 цифр", language: lang)
        case .code39:
            L10n.pick(en: "e.g. TM-M30-112", de: "z. B. TM-M30-112", ru: "напр. TM-M30-112", language: lang)
        }
    }

    private func barcodeKeyboardType(for symbology: BarcodeSymbology) -> UIKeyboardType {
        switch symbology {
        case .ean13, .upca: .numberPad
        case .code128, .code39: .asciiCapable
        }
    }

    private func barcodeSamples(for symbology: BarcodeSymbology) -> [(title: String, value: String)] {
        switch symbology {
        case .code128:
            [
                (L10n.pick(en: "Order", de: "Bestellung", ru: "Заказ", language: lang), "GP-2026-1042"),
                (L10n.pick(en: "SKU", de: "Artikel", ru: "Артикул", language: lang), "SKU-88412-A")
            ]
        case .ean13:
            [
                (L10n.pick(en: "13-digit", de: "13-stellig", ru: "13 цифр", language: lang), "4006381333931"),
                (L10n.pick(en: "12-digit", de: "12-stellig", ru: "12 цифр", language: lang), "590123412345")
            ]
        case .upca:
            [
                (L10n.pick(en: "12-digit", de: "12-stellig", ru: "12 цифр", language: lang), "036000291452"),
                (L10n.pick(en: "11-digit", de: "11-stellig", ru: "11 цифр", language: lang), "01234567890")
            ]
        case .code39:
            [
                (L10n.pick(en: "Model", de: "Modell", ru: "Модель", language: lang), "TM-M30-112"),
                (L10n.pick(en: "Bin", de: "Fach", ru: "Ячейка", language: lang), "BIN-A4/09")
            ]
        }
    }

    private func barcodeRuleHint(for symbology: BarcodeSymbology) -> String {
        switch symbology {
        case .code128:
            L10n.pick(
                en: "Printable ASCII characters. Uses Code Set B ({B) automatically for TM-m30.",
                de: "Druckbare ASCII-Zeichen. Nutzt automatisch Code Set B ({B) für TM-m30.",
                ru: "Печатные символы ASCII. Автоматически использует Code Set B ({B) для TM-m30.",
                language: lang
            )
        case .ean13:
            L10n.pick(
                en: "Requires 12 or 13 numeric digits only.",
                de: "Erfordert genau 12 oder 13 Ziffern.",
                ru: "Требуется только 12 или 13 цифр.",
                language: lang
            )
        case .upca:
            L10n.pick(
                en: "Requires 11 or 12 numeric digits only.",
                de: "Erfordert genau 11 oder 12 Ziffern.",
                ru: "Требуется только 11 или 12 цифр.",
                language: lang
            )
        case .code39:
            L10n.pick(
                en: "Uppercase A-Z, 0-9, space, and - . $ / + %.",
                de: "Großbuchstaben A-Z, 0-9, Leerzeichen sowie - . $ / + %.",
                ru: "Заглавные A-Z, 0-9, пробел и - . $ / + %.",
                language: lang
            )
        }
    }

    private func currentBarcodeValidationError() -> String? {
        let trimmed = model.barcodePayload.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            _ = try QRAndBarcodeBuilder.barcodeCommands(
                content: trimmed,
                symbology: model.barcodeSymbology
            )
            return nil
        } catch let error as BarcodeValidationError {
            switch error {
            case .emptyContent:
                return L10n.pick(
                    en: "Barcode content cannot be empty.",
                    de: "Barcode-Inhalt darf nicht leer sein.",
                    ru: "Содержимое штрихкода не может быть пустым.",
                    language: lang
                )
            case .invalidEAN13Length(let count):
                return L10n.pick(
                    en: "EAN-13 requires 12 or 13 digits (got \(count)).",
                    de: "EAN-13 erfordert 12 oder 13 Ziffern (aktuell \(count)).",
                    ru: "Для EAN-13 нужно 12 или 13 цифр (сейчас \(count)).",
                    language: lang
                )
            case .invalidEAN13Digits:
                return L10n.pick(
                    en: "EAN-13 content must contain ASCII digits (0-9) only.",
                    de: "EAN-13 darf nur Ziffern (0-9) enthalten.",
                    ru: "EAN-13 может содержать только цифры (0-9).",
                    language: lang
                )
            case .invalidUPCALength(let count):
                return L10n.pick(
                    en: "UPC-A requires 11 or 12 digits (got \(count)).",
                    de: "UPC-A erfordert 11 oder 12 Ziffern (aktuell \(count)).",
                    ru: "Для UPC-A нужно 11 или 12 цифр (сейчас \(count)).",
                    language: lang
                )
            case .invalidCode39Characters:
                return L10n.pick(
                    en: "Code 39 supports only A-Z, 0-9, space, and - . $ / + %.",
                    de: "Code 39 unterstützt nur A-Z, 0-9, Leerzeichen und - . $ / + %.",
                    ru: "Code 39 поддерживает только A-Z, 0-9, пробел и - . $ / + %.",
                    language: lang
                )
            case .unsupportedASCII:
                return L10n.pick(
                    en: "Barcode content contains unsupported characters for this symbology.",
                    de: "Der Barcode-Inhalt enthält nicht unterstützte Zeichen.",
                    ru: "Содержимое штрихкода содержит неподдерживаемые символы.",
                    language: lang
                )
            }
        } catch {
            return error.localizedDescription
        }
    }
}
