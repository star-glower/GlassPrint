import SwiftUI

public struct TemplatesGalleryView: View {
    @Binding private var document: ReceiptTemplateDocument
    @State private var isWiFiPasswordVisible = false
    @State private var selectedCategory: String = "All"
    @State private var editingItemID: UUID?
    @FocusState private var focusedItemID: UUID?

    private static let categories: [String] = [
        "All",
        "Productivity",
        "Hospitality",
        "Labels",
        "Lifestyle"
    ]

    private var filteredTemplates: [BuiltInTemplateKind] {
        guard selectedCategory != "All" else {
            return BuiltInTemplateKind.allCases
        }
        return BuiltInTemplateKind.allCases.filter { $0.category == selectedCategory }
    }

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
        VStack(alignment: .leading, spacing: 10) {
            Text("Templates")
                .font(.subheadline.weight(.semibold))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.categories, id: \.self) { category in
                        let isSelected = selectedCategory == category
                        Button {
                            guard selectedCategory != category else { return }
                            HapticEngine.impactLight()
                            withAnimation(.snappy(duration: 0.2)) {
                                selectedCategory = category
                            }
                        } label: {
                            Text(category)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill))
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            isSelected ? Color.accentColor.opacity(0.42) : Color.primary.opacity(0.06),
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(filteredTemplates) { kind in
                        let isSelected = document.kind == kind
                        Button {
                            HapticEngine.impactLight()
                            editingItemID = nil
                            focusedItemID = nil
                            document = ReceiptTemplateDocument.preset(kind)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Image(systemName: kind.icon)
                                        .font(.headline)
                                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)

                                    Spacer(minLength: 0)

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(Color.accentColor)
                                    } else {
                                        Text(kind.category)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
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
                            .frame(width: 156, height: 102, alignment: .topLeading)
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
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                Text(itemsSectionTitle)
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
                    let newItem = ReceiptLineItem(label: "", value: "", isChecked: false)
                    document.items.append(newItem)
                    if isChecklistKind {
                        editingItemID = newItem.id
                        focusedItemID = newItem.id
                    }
                } label: {
                    Label("Add", systemImage: "plus.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color.accentColor.opacity(0.14))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.accentColor.opacity(0.24), lineWidth: 1)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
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
        let isChecked = item.wrappedValue.isChecked

        HStack(spacing: 8) {
            if isChecklistKind {
                Button {
                    HapticEngine.impactLight()
                    item.wrappedValue.isChecked.toggle()
                    if item.wrappedValue.isChecked && editingItemID == itemID {
                        editingItemID = nil
                        focusedItemID = nil
                    }
                } label: {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isChecked ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChecked ? "Mark incomplete" : "Mark complete")

                if isChecked && editingItemID != itemID && !item.wrappedValue.label.isEmpty {
                    Button {
                        editingItemID = itemID
                        focusedItemID = itemID
                    } label: {
                        Text(item.wrappedValue.label)
                            .font(.body)
                            .strikethrough(true, color: .secondary)
                            .foregroundStyle(.secondary)
                            .opacity(0.65)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                            .padding(.horizontal, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(.secondarySystemGroupedBackground))
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Tap to edit item")
                } else {
                    TextField(labelPlaceholder, text: item.label)
                        .textFieldStyle(.roundedBorder)
                        .foregroundStyle(isChecked ? .secondary : .primary)
                        .opacity(isChecked ? 0.65 : 1.0)
                        .focused($focusedItemID, equals: itemID)
                        .onSubmit {
                            if editingItemID == itemID {
                                editingItemID = nil
                            }
                        }
                }

                if showsValueFieldForChecklist {
                    TextField(valuePlaceholder, text: item.value)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(isChecked ? .secondary : .primary)
                        .opacity(isChecked ? 0.65 : 1.0)
                        .frame(width: 76)
                }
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
                if editingItemID == itemID {
                    editingItemID = nil
                }
                if focusedItemID == itemID {
                    focusedItemID = nil
                }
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

    private var isChecklistKind: Bool {
        switch document.kind {
        case .dailyTodo, .pomodoroSprint, .packingList, .habitTracker:
            true
        case .kitchenTicket, .wifiGuestCard, .blankReceipt, .boardingPass, .recipeCard, .shippingLabel:
            false
        }
    }

    private var showsValueFieldForChecklist: Bool {
        switch document.kind {
        case .pomodoroSprint, .packingList, .habitTracker:
            true
        case .dailyTodo, .kitchenTicket, .wifiGuestCard, .blankReceipt, .boardingPass, .recipeCard, .shippingLabel:
            false
        }
    }

    private var itemsSectionTitle: String {
        switch document.kind {
        case .dailyTodo: "To-Do Items"
        case .kitchenTicket: "Order Items"
        case .wifiGuestCard: "Network Details"
        case .blankReceipt: "Line Items"
        case .boardingPass: "Flight Details"
        case .pomodoroSprint: "Focus Blocks"
        case .recipeCard: "Ingredients & Steps"
        case .packingList: "Packing Items"
        case .shippingLabel: "Address & Package"
        case .habitTracker: "Habits"
        }
    }

    private var labelPlaceholder: String {
        switch document.kind {
        case .dailyTodo: "Task"
        case .kitchenTicket: "Dish / Modifier"
        case .wifiGuestCard: "Info label"
        case .blankReceipt: "Description"
        case .boardingPass: "Field (e.g. Gate)"
        case .pomodoroSprint: "Sprint task"
        case .recipeCard: "Ingredient / Step"
        case .packingList: "Item"
        case .shippingLabel: "Label (e.g. TO)"
        case .habitTracker: "Habit"
        }
    }

    private var valuePlaceholder: String {
        switch document.kind {
        case .dailyTodo: "Tag"
        case .kitchenTicket: "Qty"
        case .wifiGuestCard: "Value"
        case .blankReceipt: "Amount"
        case .boardingPass: "Value"
        case .pomodoroSprint: "Time"
        case .recipeCard: "Qty"
        case .packingList: "Qty"
        case .shippingLabel: "Value"
        case .habitTracker: "Days"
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
