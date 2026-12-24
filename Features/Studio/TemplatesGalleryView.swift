import SwiftUI

public struct TemplatesGalleryView: View {
    @Binding private var document: ReceiptTemplateDocument
    @State private var isWiFiPasswordVisible = false

    public init(document: Binding<ReceiptTemplateDocument>) {
        self._document = document
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            presetStrip
            headerCard

            if document.kind == .wifiGuestCard {
                wifiCredentialsCard
            }

            lineItemsCard
            qrAndFooterCard
        }
    }

    // MARK: - Horizontal Preset Strip

    private var presetStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Templates")
                .font(.subheadline.weight(.semibold))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(BuiltInTemplateKind.allCases) { kind in
                        let isSelected = document.kind == kind
                        Button {
                            HapticEngine.impactLight()
                            document = ReceiptTemplateDocument.preset(kind)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: kind.icon)
                                        .font(.headline)
                                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                    Spacer(minLength: 0)
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(kind.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(kind.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .padding(12)
                            .frame(width: 152, height: 96, alignment: .topLeading)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color(.tertiarySystemGroupedBackground))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                                        lineWidth: isSelected ? 1.8 : 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Title & Subtitle

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Receipt Header")
                .font(.subheadline.weight(.semibold))

            TextField("Title", text: $document.title)
                .textFieldStyle(.roundedBorder)

            TextField("Subtitle (optional)", text: $document.subtitle)
                .textFieldStyle(.roundedBorder)

            Toggle(isOn: $document.includeTimestamp) {
                Label("Include Timestamp", systemImage: "clock")
                    .font(.subheadline)
            }
            .onChange(of: document.includeTimestamp) { _, _ in
                HapticEngine.impactLight()
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Wi-Fi Guest Card Fields

    private var wifiCredentialsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Wi-Fi Guest Details", systemImage: "wifi")
                .font(.subheadline.weight(.semibold))

            TextField("Network Name (SSID)", text: $document.wifiSSID)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            Picker("Security", selection: $document.wifiSecurity) {
                ForEach(WiFiSecurityType.allCases) { security in
                    Text(wifiSecurityLabel(security)).tag(security)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: document.wifiSecurity) { _, _ in
                HapticEngine.impactLight()
            }

            if document.wifiSecurity != .none {
                HStack(spacing: 8) {
                    Group {
                        if isWiFiPasswordVisible {
                            TextField("Password", text: $document.wifiPassword)
                        } else {
                            SecureField("Password", text: $document.wifiPassword)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    Button {
                        HapticEngine.impactLight()
                        isWiFiPasswordVisible.toggle()
                    } label: {
                        Image(systemName: isWiFiPasswordVisible ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(.tertiarySystemFill))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isWiFiPasswordVisible ? "Hide password" : "Show password")
                }
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Editable Line Items

    private var lineItemsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(document.kind == .dailyTodo ? "To-Do Items" : "Line Items")
                    .font(.subheadline.weight(.semibold))

                Text("\(document.items.count)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))

                Spacer()

                Button {
                    HapticEngine.impactLight()
                    document.items.append(ReceiptLineItem(label: "", value: "", isChecked: false))
                } label: {
                    Label("Add", systemImage: "plus.circle.fill")
                        .font(.caption.weight(.semibold))
                }
                .adaptiveGlassButton(prominent: false)
            }

            if document.items.isEmpty {
                HStack {
                    Text("No line items yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Add First Item") {
                        HapticEngine.impactLight()
                        document.items.append(ReceiptLineItem(label: "", value: "", isChecked: false))
                    }
                    .font(.caption.weight(.medium))
                }
                .padding(.vertical, 6)
            } else {
                ForEach($document.items) { $item in
                    itemRow(item: $item)
                }
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    @ViewBuilder
    private func itemRow(item: Binding<ReceiptLineItem>) -> some View {
        let itemID = item.wrappedValue.id

        HStack(spacing: 8) {
            if document.kind == .dailyTodo {
                Button {
                    HapticEngine.impactLight()
                    item.wrappedValue.isChecked.toggle()
                } label: {
                    Image(systemName: item.wrappedValue.isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(item.wrappedValue.isChecked ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.wrappedValue.isChecked ? "Mark incomplete" : "Mark complete")

                TextField("Task", text: item.label)
                    .textFieldStyle(.roundedBorder)
                    .strikethrough(item.wrappedValue.isChecked, color: .secondary)
            } else {
                TextField(labelPlaceholder, text: item.label)
                    .textFieldStyle(.roundedBorder)

                TextField(valuePlaceholder, text: item.value)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 96)
            }

            Button(role: .destructive) {
                HapticEngine.impactLight()
                document.items.removeAll { $0.id == itemID }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete item")
        }
    }

    // MARK: - QR & Footer

    private var qrAndFooterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("QR Code & Footer")
                .font(.subheadline.weight(.semibold))

            Toggle(isOn: $document.includeQRCode) {
                Label("Include QR Code", systemImage: "qrcode")
                    .font(.subheadline)
            }
            .onChange(of: document.includeQRCode) { _, _ in
                HapticEngine.impactLight()
            }

            if document.includeQRCode {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("QR Payload (URL or text)", text: $document.qrPayload)
                        .font(.caption.monospaced())
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if document.kind == .wifiGuestCard {
                        if document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("Leave blank to encode the Wi-Fi credentials above automatically.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            HapticEngine.impactLight()
                            document.qrPayload = QRAndBarcodeBuilder.wifiPayload(
                                ssid: document.wifiSSID,
                                password: document.wifiPassword,
                                security: document.wifiSecurity
                            )
                        } label: {
                            Label("Sync QR from Wi-Fi Credentials", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            Divider()

            TextField("Footer note", text: $document.footerNote, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Helpers

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.tertiarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    private var labelPlaceholder: String {
        switch document.kind {
        case .kitchenTicket: "Dish / Modifier"
        case .wifiGuestCard: "Info label"
        case .dailyTodo: "Task"
        case .blankReceipt: "Description"
        }
    }

    private var valuePlaceholder: String {
        switch document.kind {
        case .kitchenTicket: "Qty"
        case .wifiGuestCard: "Value"
        case .dailyTodo: "Tag"
        case .blankReceipt: "Amount"
        }
    }

    private func wifiSecurityLabel(_ security: WiFiSecurityType) -> String {
        switch security {
        case .wpa: "WPA"
        case .wep: "WEP"
        case .none: "Open"
        }
    }
}
