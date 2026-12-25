import SwiftUI
import UniformTypeIdentifiers

private struct PresetsJSONFileDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

public struct TemplatesGalleryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Binding private var document: ReceiptTemplateDocument
    @State private var isWiFiPasswordVisible = false
    @State private var selectedCategory: String = "All"
    @State private var editingItemID: UUID?
    @FocusState private var focusedItemID: UUID?
    @State private var renameTarget: SavedPrintPreset?
    @State private var renameText: String = ""
    @State private var isShowingRenameAlert = false
    @State private var isExportingJSON = false
    @State private var exportDocument: PresetsJSONFileDocument?
    @State private var isImportingJSON = false
    @State private var presetFeedbackMessage: String?
    @State private var isPresetFeedbackError = false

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
            myPresetsSection
            presetStrip
            headerCard

            if document.kind == .wifiGuestCard {
                wifiCredentialsCard
            }

            lineItemsCard
            qrAndFooterCard
        }
        .alert(
            L10n.pick(en: "Rename Preset", de: "Preset umbenennen", ru: "Переименовать пресет", language: lang),
            isPresented: $isShowingRenameAlert
        ) {
            TextField(
                L10n.pick(en: "Preset name", de: "Preset-Name", ru: "Название пресета", language: lang),
                text: $renameText
            )
            Button(L10n.t(.cancel, lang), role: .cancel) {
                renameTarget = nil
            }
            Button(L10n.t(.save, lang)) {
                if let target = renameTarget {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        HapticEngine.impactLight()
                        appState.renamePreset(id: target.id, to: trimmed)
                    }
                }
                renameTarget = nil
            }
        }
        .fileExporter(
            isPresented: $isExportingJSON,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "GlassPrint-Presets"
        ) { result in
            switch result {
            case .success:
                showPresetFeedback(
                    L10n.pick(
                        en: "Presets exported successfully.",
                        de: "Presets erfolgreich exportiert.",
                        ru: "Пресеты успешно экспортированы.",
                        language: lang
                    ),
                    isError: false
                )
            case .failure(let error):
                showPresetFeedback(
                    L10n.pick(
                        en: "Export failed: \(error.localizedDescription)",
                        de: "Export fehlgeschlagen: \(error.localizedDescription)",
                        ru: "Ошибка экспорта: \(error.localizedDescription)",
                        language: lang
                    ),
                    isError: true
                )
            }
            exportDocument = nil
        }
        .fileImporter(
            isPresented: $isImportingJSON,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handlePresetImport(result)
        }
    }

    // MARK: - My Presets

    private var myPresetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(L10n.t(.myPresets, lang), systemImage: "bookmark.fill")
                    .font(.subheadline.weight(.semibold))

                Text("\(appState.savedPresets.count)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))

                Spacer(minLength: 0)

                Button {
                    HapticEngine.impactLight()
                    appState.saveCurrentAsPreset()
                    showPresetFeedback(
                        L10n.pick(
                            en: "Saved current document to My Presets.",
                            de: "Aktuelles Dokument unter „Meine Presets“ gespeichert.",
                            ru: "Текущий документ сохранён в «Мои пресеты».",
                            language: lang
                        ),
                        isError: false
                    )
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

            HStack(spacing: 8) {
                Button {
                    HapticEngine.impactLight()
                    guard let data = appState.exportPresetsJSON() else {
                        showPresetFeedback(
                            L10n.pick(
                                en: "Could not prepare presets JSON for export.",
                                de: "Presets-JSON konnte nicht für den Export vorbereitet werden.",
                                ru: "Не удалось подготовить JSON пресетов для экспорта.",
                                language: lang
                            ),
                            isError: true
                        )
                        return
                    }
                    exportDocument = PresetsJSONFileDocument(data: data)
                    isExportingJSON = true
                } label: {
                    Label(
                        L10n.pick(en: "Export JSON", de: "JSON exportieren", ru: "Экспорт JSON", language: lang),
                        systemImage: "square.and.arrow.up"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(appState.savedPresets.isEmpty ? Color.secondary : Color.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(appState.savedPresets.isEmpty)

                Button {
                    HapticEngine.impactLight()
                    isImportingJSON = true
                } label: {
                    Label(
                        L10n.pick(en: "Import JSON", de: "JSON importieren", ru: "Импорт JSON", language: lang),
                        systemImage: "square.and.arrow.down"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }

            if let presetFeedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: isPresetFeedbackError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(isPresetFeedbackError ? .orange : .green)
                    Text(presetFeedbackMessage)
                        .font(.caption2)
                        .foregroundStyle(isPresetFeedbackError ? .orange : .secondary)
                        .lineLimit(2)
                }
            }

            if appState.savedPresets.isEmpty {
                Text(
                    L10n.pick(
                        en: "Save your favorite templates, notes, QR labels, banners, or tags for one-tap reuse.",
                        de: "Speichere deine bevorzugten Vorlagen, Notizen, QR-Etiketten, Banner oder Tags für den Schnellzugriff.",
                        ru: "Сохраняйте любимые шаблоны, заметки, QR-метки, баннеры и этикетки для быстрого повтора.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(appState.savedPresets) { preset in
                            savedPresetCard(preset)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private func savedPresetCard(_ preset: SavedPrintPreset) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    applySavedPreset(preset)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: preset.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        if preset.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Menu {
                    presetMenuItems(preset)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(
                    L10n.pick(en: "Preset actions", de: "Preset-Aktionen", ru: "Действия с пресетом", language: lang)
                )
            }

            Button {
                applySavedPreset(preset)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(preset.kindDisplayName(for: lang))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(width: 172, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    preset.isPinned ? Color.orange.opacity(0.38) : Color.primary.opacity(0.08),
                    lineWidth: preset.isPinned ? 1.2 : 1
                )
        )
        .contextMenu {
            presetMenuItems(preset)
        }
    }

    @ViewBuilder
    private func presetMenuItems(_ preset: SavedPrintPreset) -> some View {
        Button {
            HapticEngine.impactLight()
            appState.togglePinPreset(id: preset.id)
        } label: {
            Label(
                preset.isPinned
                    ? L10n.pick(en: "Unpin", de: "Lösen", ru: "Открепить", language: lang)
                    : L10n.pick(en: "Pin", de: "Anheften", ru: "Закрепить", language: lang),
                systemImage: preset.isPinned ? "pin.slash" : "pin"
            )
        }

        Button {
            renameTarget = preset
            renameText = preset.name
            isShowingRenameAlert = true
        } label: {
            Label(
                L10n.pick(en: "Rename", de: "Umbenennen", ru: "Переименовать", language: lang),
                systemImage: "pencil"
            )
        }

        Button {
            HapticEngine.impactLight()
            appState.duplicatePreset(id: preset.id)
        } label: {
            Label(
                L10n.pick(en: "Duplicate", de: "Duplizieren", ru: "Дублировать", language: lang),
                systemImage: "plus.square.on.square"
            )
        }

        Divider()

        Button(role: .destructive) {
            HapticEngine.impactLight()
            appState.deletePreset(id: preset.id)
        } label: {
            Label(L10n.t(.delete, lang), systemImage: "trash")
        }
    }

    private func applySavedPreset(_ preset: SavedPrintPreset) {
        HapticEngine.impactLight()
        editingItemID = nil
        focusedItemID = nil
        appState.applyPreset(preset)
        showPresetFeedback(
            L10n.pick(
                en: "Loaded \"\(preset.name)\".",
                de: "„\(preset.name)“ geladen.",
                ru: "Загружен пресет «\(preset.name)».",
                language: lang
            ),
            isError: false
        )
    }

    private func handlePresetImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            guard let data = try? Data(contentsOf: url) else {
                showPresetFeedback(
                    L10n.pick(
                        en: "Could not read selected file.",
                        de: "Die ausgewählte Datei konnte nicht gelesen werden.",
                        ru: "Не удалось прочитать выбранный файл.",
                        language: lang
                    ),
                    isError: true
                )
                return
            }
            let importedCount = appState.importPresetsJSON(data)
            if importedCount > 0 {
                HapticEngine.impactLight()
                showPresetFeedback(importedPresetsMessage(count: importedCount), isError: false)
            } else {
                showPresetFeedback(
                    L10n.pick(
                        en: "No valid presets found in file.",
                        de: "Keine gültigen Presets in der Datei gefunden.",
                        ru: "В файле не найдены подходящие пресеты.",
                        language: lang
                    ),
                    isError: true
                )
            }
        case .failure(let error):
            showPresetFeedback(
                L10n.pick(
                    en: "Import failed: \(error.localizedDescription)",
                    de: "Import fehlgeschlagen: \(error.localizedDescription)",
                    ru: "Ошибка импорта: \(error.localizedDescription)",
                    language: lang
                ),
                isError: true
            )
        }
    }

    private func importedPresetsMessage(count: Int) -> String {
        switch lang {
        case .english:
            return "Imported \(count) \(count == 1 ? "preset" : "presets")."
        case .german:
            return "\(count) \(count == 1 ? "Preset" : "Presets") importiert."
        case .russian:
            let mod100 = count % 100
            let mod10 = count % 10
            let noun: String
            if mod100 >= 11 && mod100 <= 14 {
                noun = "пресетов"
            } else if mod10 == 1 {
                noun = "пресет"
            } else if mod10 >= 2 && mod10 <= 4 {
                noun = "пресета"
            } else {
                noun = "пресетов"
            }
            return "Импортировано: \(count) \(noun)."
        }
    }

    private func showPresetFeedback(_ message: String, isError: Bool) {
        presetFeedbackMessage = message
        isPresetFeedbackError = isError
    }

    // MARK: - Horizontal Preset Strip

    private var presetStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t(.modeTemplates, lang))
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
                            Text(localizedCategoryTitle(category))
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
                            document = ReceiptTemplateDocument.preset(kind, language: lang)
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
                                        Text(kind.category(for: lang))
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(kind.title(for: lang))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(kind.subtitle(for: lang))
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
            Text(L10n.pick(en: "Receipt Header", de: "Bon-Kopfzeile", ru: "Заголовок чека", language: lang))
                .font(.subheadline.weight(.semibold))

            TextField(L10n.pick(en: "Title", de: "Titel", ru: "Заголовок", language: lang), text: $document.title)
                .textFieldStyle(.roundedBorder)

            TextField(
                L10n.pick(en: "Subtitle (optional)", de: "Untertitel (optional)", ru: "Подзаголовок (необязательно)", language: lang),
                text: $document.subtitle
            )
            .textFieldStyle(.roundedBorder)

            Toggle(isOn: $document.includeTimestamp) {
                Label(
                    L10n.pick(en: "Include Timestamp", de: "Zeitstempel einfügen", ru: "Добавить дату и время", language: lang),
                    systemImage: "clock"
                )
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
            Label(
                L10n.pick(en: "Wi-Fi Guest Details", de: "Gäste-WLAN-Daten", ru: "Данные гостевого Wi-Fi", language: lang),
                systemImage: "wifi"
            )
            .font(.subheadline.weight(.semibold))

            TextField(
                L10n.pick(en: "Network Name (SSID)", de: "Netzwerkname (SSID)", ru: "Имя сети (SSID)", language: lang),
                text: $document.wifiSSID
            )
            .textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Picker(
                L10n.pick(en: "Security", de: "Sicherheit", ru: "Защита", language: lang),
                selection: $document.wifiSecurity
            ) {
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
                            TextField(
                                L10n.pick(en: "Password", de: "Passwort", ru: "Пароль", language: lang),
                                text: $document.wifiPassword
                            )
                        } else {
                            SecureField(
                                L10n.pick(en: "Password", de: "Passwort", ru: "Пароль", language: lang),
                                text: $document.wifiPassword
                            )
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
                    .accessibilityLabel(
                        isWiFiPasswordVisible
                            ? L10n.pick(en: "Hide password", de: "Passwort ausblenden", ru: "Скрыть пароль", language: lang)
                            : L10n.pick(en: "Show password", de: "Passwort anzeigen", ru: "Показать пароль", language: lang)
                    )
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
                    Label(
                        L10n.pick(en: "Add", de: "Hinzufügen", ru: "Добавить", language: lang),
                        systemImage: "plus.circle.fill"
                    )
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
                    Text(L10n.pick(en: "No line items yet.", de: "Noch keine Einträge.", ru: "Список пока пуст.", language: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(
                        L10n.pick(
                            en: "Add First Item",
                            de: "Ersten Eintrag hinzufügen",
                            ru: "Добавить первый пункт",
                            language: lang
                        )
                    ) {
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
                .accessibilityLabel(
                    isChecked
                        ? L10n.pick(en: "Mark incomplete", de: "Als offen markieren", ru: "Отметить невыполненным", language: lang)
                        : L10n.pick(en: "Mark complete", de: "Als erledigt markieren", ru: "Отметить выполненным", language: lang)
                )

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
                    .accessibilityHint(
                        L10n.pick(en: "Tap to edit item", de: "Zum Bearbeiten tippen", ru: "Нажмите для изменения", language: lang)
                    )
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
            .accessibilityLabel(L10n.pick(en: "Delete item", de: "Eintrag löschen", ru: "Удалить пункт", language: lang))
        }
    }

    // MARK: - QR & Footer

    private var qrAndFooterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.pick(en: "QR Code & Footer", de: "QR-Code & Fußzeile", ru: "QR-код и подпись", language: lang))
                .font(.subheadline.weight(.semibold))

            Toggle(isOn: $document.includeQRCode) {
                Label(
                    L10n.pick(en: "Include QR Code", de: "QR-Code einfügen", ru: "Добавить QR-код", language: lang),
                    systemImage: "qrcode"
                )
                .font(.subheadline)
            }
            .onChange(of: document.includeQRCode) { _, _ in
                HapticEngine.impactLight()
            }

            if document.includeQRCode {
                VStack(alignment: .leading, spacing: 6) {
                    TextField(
                        L10n.pick(
                            en: "QR Payload (URL or text)",
                            de: "QR-Inhalt (URL oder Text)",
                            ru: "Содержимое QR (URL или текст)",
                            language: lang
                        ),
                        text: $document.qrPayload
                    )
                    .font(.caption.monospaced())
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    if document.kind == .wifiGuestCard {
                        if document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(
                                L10n.pick(
                                    en: "Leave blank to encode the Wi-Fi credentials above automatically.",
                                    de: "Leer lassen, um die WLAN-Zugangsdaten oben automatisch zu kodieren.",
                                    ru: "Оставьте пустым, чтобы автоматически закодировать данные Wi-Fi выше.",
                                    language: lang
                                )
                            )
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
                            Label(
                                L10n.pick(
                                    en: "Sync QR from Wi-Fi Credentials",
                                    de: "QR aus WLAN-Daten übernehmen",
                                    ru: "Обновить QR из данных Wi-Fi",
                                    language: lang
                                ),
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                            .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            Divider()

            TextField(
                L10n.pick(en: "Footer note", de: "Fußzeilentext", ru: "Подпись внизу", language: lang),
                text: $document.footerNote,
                axis: .vertical
            )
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

    private func localizedCategoryTitle(_ category: String) -> String {
        switch category {
        case "All":
            L10n.pick(en: "All", de: "Alle", ru: "Все", language: lang)
        case "Productivity":
            L10n.pick(en: "Productivity", de: "Produktivität", ru: "Продуктивность", language: lang)
        case "Hospitality":
            L10n.pick(en: "Hospitality", de: "Gastronomie", ru: "Сервис", language: lang)
        case "Labels":
            L10n.pick(en: "Labels", de: "Etiketten", ru: "Этикетки", language: lang)
        case "Lifestyle":
            L10n.pick(en: "Lifestyle", de: "Alltag", ru: "Жизнь", language: lang)
        default:
            category
        }
    }

    private var itemsSectionTitle: String {
        switch document.kind {
        case .dailyTodo:
            L10n.pick(en: "To-Do Items", de: "Aufgaben", ru: "Задачи", language: lang)
        case .kitchenTicket:
            L10n.pick(en: "Order Items", de: "Bestellpositionen", ru: "Позиции заказа", language: lang)
        case .wifiGuestCard:
            L10n.pick(en: "Network Details", de: "Netzwerkdetails", ru: "Детали сети", language: lang)
        case .blankReceipt:
            L10n.pick(en: "Line Items", de: "Positionen", ru: "Позиции", language: lang)
        case .boardingPass:
            L10n.pick(en: "Flight Details", de: "Flugdetails", ru: "Данные рейса", language: lang)
        case .pomodoroSprint:
            L10n.pick(en: "Focus Blocks", de: "Fokus-Blöcke", ru: "Блоки фокуса", language: lang)
        case .recipeCard:
            L10n.pick(en: "Ingredients & Steps", de: "Zutaten & Schritte", ru: "Ингредиенты и шаги", language: lang)
        case .packingList:
            L10n.pick(en: "Packing Items", de: "Packliste", ru: "Вещи в дорогу", language: lang)
        case .shippingLabel:
            L10n.pick(en: "Address & Package", de: "Adresse & Paket", ru: "Адрес и посылка", language: lang)
        case .habitTracker:
            L10n.pick(en: "Habits", de: "Gewohnheiten", ru: "Привычки", language: lang)
        }
    }

    private var labelPlaceholder: String {
        switch document.kind {
        case .dailyTodo:
            L10n.pick(en: "Task", de: "Aufgabe", ru: "Задача", language: lang)
        case .kitchenTicket:
            L10n.pick(en: "Dish / Modifier", de: "Gericht / Hinweis", ru: "Блюдо / комментарий", language: lang)
        case .wifiGuestCard:
            L10n.pick(en: "Info label", de: "Bezeichnung", ru: "Подпись", language: lang)
        case .blankReceipt:
            L10n.pick(en: "Description", de: "Beschreibung", ru: "Описание", language: lang)
        case .boardingPass:
            L10n.pick(en: "Field (e.g. Gate)", de: "Feld (z. B. Gate)", ru: "Поле (напр. Выход)", language: lang)
        case .pomodoroSprint:
            L10n.pick(en: "Sprint task", de: "Sprint-Aufgabe", ru: "Задача спринта", language: lang)
        case .recipeCard:
            L10n.pick(en: "Ingredient / Step", de: "Zutat / Schritt", ru: "Ингредиент / шаг", language: lang)
        case .packingList:
            L10n.pick(en: "Item", de: "Artikel", ru: "Вещь", language: lang)
        case .shippingLabel:
            L10n.pick(en: "Label (e.g. TO)", de: "Feld (z. B. AN)", ru: "Поле (напр. КОМУ)", language: lang)
        case .habitTracker:
            L10n.pick(en: "Habit", de: "Gewohnheit", ru: "Привычка", language: lang)
        }
    }

    private var valuePlaceholder: String {
        switch document.kind {
        case .dailyTodo:
            L10n.pick(en: "Tag", de: "Tag", ru: "Метка", language: lang)
        case .kitchenTicket:
            L10n.pick(en: "Qty", de: "Menge", ru: "Кол-во", language: lang)
        case .wifiGuestCard:
            L10n.pick(en: "Value", de: "Wert", ru: "Значение", language: lang)
        case .blankReceipt:
            L10n.pick(en: "Amount", de: "Betrag", ru: "Сумма", language: lang)
        case .boardingPass:
            L10n.pick(en: "Value", de: "Wert", ru: "Значение", language: lang)
        case .pomodoroSprint:
            L10n.pick(en: "Time", de: "Zeit", ru: "Время", language: lang)
        case .recipeCard:
            L10n.pick(en: "Qty", de: "Menge", ru: "Кол-во", language: lang)
        case .packingList:
            L10n.pick(en: "Qty", de: "Menge", ru: "Кол-во", language: lang)
        case .shippingLabel:
            L10n.pick(en: "Value", de: "Wert", ru: "Значение", language: lang)
        case .habitTracker:
            L10n.pick(en: "Days", de: "Tage", ru: "Дни", language: lang)
        }
    }

    private func wifiSecurityLabel(_ security: WiFiSecurityType) -> String {
        switch security {
        case .wpa: "WPA"
        case .wep: "WEP"
        case .none: L10n.pick(en: "Open", de: "Offen", ru: "Открытая", language: lang)
        }
    }
}
