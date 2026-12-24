import SwiftUI

public struct QRLabelEditorView: View {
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
            Text("Label Type")
                .font(.subheadline.weight(.semibold))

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
                                Text(kind.title)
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
            Text("Label Header")
                .font(.subheadline.weight(.semibold))

            TextField("Headline (e.g. Guest Wi-Fi)", text: $model.headline)
                .textFieldStyle(.roundedBorder)

            TextField("Subtitle (optional)", text: $model.subtitle)
                .textFieldStyle(.roundedBorder)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Wi-Fi Section

    private var wifiSectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Wi-Fi Credentials", systemImage: "wifi")
                .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 4) {
                Text("Network Name (SSID)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("e.g. Studio-Guest", text: $model.wifiSSID)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Security")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Picker("Security", selection: $model.wifiSecurity) {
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
                    Text("Password")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Group {
                            if isPasswordVisible {
                                TextField("Network password", text: $model.wifiPassword)
                            } else {
                                SecureField("Network password", text: $model.wifiPassword)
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
                        .accessibilityLabel(isPasswordVisible ? "Hide password" : "Show password")
                    }
                }
            } else {
                Text("Open networks do not include a password in the QR payload.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Toggle(isOn: $model.wifiHidden) {
                Text("Hidden Network")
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
            Label("Link Destination", systemImage: "link")
                .font(.subheadline.weight(.semibold))

            TextField("https://example.com", text: $model.textOrURL)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            sampleChipsRow(samples: [
                ("Menu", "https://example.com/menu"),
                ("Review", "https://example.com/review"),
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
            Label("QR Text Payload", systemImage: "text.alignleft")
                .font(.subheadline.weight(.semibold))

            TextField("Enter message to encode...", text: $model.textOrURL, axis: .vertical)
                .lineLimit(3...6)
                .textFieldStyle(.roundedBorder)

            sampleChipsRow(samples: [
                ("Order Ticket", "ORDER #1042 • TABLE 12 • READY"),
                ("Asset Tag", "ASSET: TM-M30-M335B-01"),
                ("Thank You", "Thank you for visiting!")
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
            Label("Contact Card (vCard)", systemImage: "person.crop.square")
                .font(.subheadline.weight(.semibold))

            vcardTextField(
                label: "Full Name",
                placeholder: "e.g. Alex Rivera",
                text: $model.vcardName,
                contentType: .name,
                autocapitalization: .words
            )

            vcardTextField(
                label: "Organization",
                placeholder: "Company or studio (optional)",
                text: $model.vcardOrg,
                contentType: .organizationName,
                autocapitalization: .words
            )

            vcardTextField(
                label: "Phone",
                placeholder: "+1 555-0199",
                text: $model.vcardPhone,
                keyboard: .phonePad,
                contentType: .telephoneNumber,
                autocapitalization: .never,
                disableAutocorrection: true
            )

            vcardTextField(
                label: "Email",
                placeholder: "alex@example.com",
                text: $model.vcardEmail,
                keyboard: .emailAddress,
                contentType: .emailAddress,
                autocapitalization: .never,
                disableAutocorrection: true
            )

            vcardTextField(
                label: "Website",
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
                    Text("vCard Preview")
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
                Text("Enter at least a name, phone number, or email to generate a scannable contact QR code.")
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
            Label("1D Barcode", systemImage: "barcode")
                .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 4) {
                Text("Symbology")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Picker("Symbology", selection: $model.barcodeSymbology) {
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
                Text("Barcode Payload")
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
                    Text(validationError ?? "Valid \(model.barcodeSymbology.displayName) payload.")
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
            Text("Footer Note")
                .font(.subheadline.weight(.semibold))
            TextField("Optional bottom caption", text: $model.footer)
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
        case .none: "Open"
        }
    }

    private func barcodePlaceholder(for symbology: BarcodeSymbology) -> String {
        switch symbology {
        case .code128: "e.g. GP-2026-1042"
        case .ean13: "12 or 13 digits"
        case .upca: "11 or 12 digits"
        case .code39: "e.g. TM-M30-112"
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
            [("Order", "GP-2026-1042"), ("SKU", "SKU-88412-A")]
        case .ean13:
            [("13-digit", "4006381333931"), ("12-digit", "590123412345")]
        case .upca:
            [("12-digit", "036000291452"), ("11-digit", "01234567890")]
        case .code39:
            [("Model", "TM-M30-112"), ("Bin", "BIN-A4/09")]
        }
    }

    private func barcodeRuleHint(for symbology: BarcodeSymbology) -> String {
        switch symbology {
        case .code128:
            "Printable ASCII characters. Uses Code Set B ({B) automatically for TM-m30."
        case .ean13:
            "Requires 12 or 13 numeric digits only."
        case .upca:
            "Requires 11 or 12 numeric digits only."
        case .code39:
            "Uppercase A-Z, 0-9, space, and - . $ / + %."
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
            return error.localizedDescription
        } catch {
            return error.localizedDescription
        }
    }
}
