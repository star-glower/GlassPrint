import SwiftUI

/// Native history sheet listing recent ESC/POS print jobs with search, swipe-to-delete,
/// confirmation-guarded clearing, and one-tap reprinting.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `List` rows.
public struct PrintHistorySheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var lang

    @State private var entries: [PrintHistoryEntry] = []
    @State private var searchText: String = ""
    @State private var reprintingID: UUID?
    @State private var showClearConfirmation: Bool = false

    private static let byteCountFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB]
        formatter.countStyle = .file
        return formatter
    }()

    private static let timestampFormatters: [AppLanguage: DateFormatter] = {
        var map: [AppLanguage: DateFormatter] = [:]
        for language in AppLanguage.allCases {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: language.localeIdentifier)
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            map[language] = formatter
        }
        return map
    }()

    public init() {}

    public var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView(
                        L10n.pick(
                            en: "No Print History",
                            de: "Kein Druckverlauf",
                            ru: "История печати пуста",
                            language: lang
                        ),
                        systemImage: "clock.arrow.circlepath",
                        description: Text(
                            L10n.pick(
                                en: "Printed receipts, labels, and creative jobs appear here for one-tap reprinting. Up to \(PrintHistoryStore.maxEntries) recent jobs are kept on this device.",
                                de: "Gedruckte Belege, Etiketten und kreative Druckaufträge erscheinen hier zum sofortigen Nachdruck. Bis zu \(PrintHistoryStore.maxEntries) letzte Aufträge werden lokal gespeichert.",
                                ru: "Напечатанные чеки, этикетки и творческие задания появятся здесь для повторной печати одним нажатием. На устройстве хранятся до \(PrintHistoryStore.maxEntries) последних заданий.",
                                language: lang
                            )
                        )
                    )
                } else if filteredEntries.isEmpty {
                    ContentUnavailableView(
                        L10n.pick(
                            en: "No Results for \"\(searchText)\"",
                            de: "Keine Ergebnisse für „\(searchText)“",
                            ru: "Нет результатов для «\(searchText)»",
                            language: lang
                        ),
                        systemImage: "magnifyingglass",
                        description: Text(
                            L10n.pick(
                                en: "Try a different title, mode, or snippet.",
                                de: "Versuche es mit einem anderen Titel, Modus oder Textauszug.",
                                ru: "Попробуйте другое название, режим или фрагмент текста.",
                                language: lang
                            )
                        )
                    )
                } else {
                    historyList
                }
            }
            .navigationTitle(
                L10n.pick(
                    en: "Print History",
                    de: "Druckverlauf",
                    ru: "История печати",
                    language: lang
                )
            )
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                prompt: L10n.pick(
                    en: "Search title, mode, or snippet",
                    de: "Titel, Modus oder Auszug suchen",
                    ru: "Поиск по названию, режиму или тексту",
                    language: lang
                )
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t(.done, lang)) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(
                        L10n.pick(
                            en: "Clear All",
                            de: "Alle löschen",
                            ru: "Очистить всё",
                            language: lang
                        ),
                        role: .destructive
                    ) {
                        showClearConfirmation = true
                    }
                    .disabled(entries.isEmpty || appState.isPrinting || reprintingID != nil)
                }
            }
            .confirmationDialog(
                L10n.pick(
                    en: "Clear All Print History?",
                    de: "Gesamten Druckverlauf löschen?",
                    ru: "Очистить всю историю печати?",
                    language: lang
                ),
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button(clearConfirmButtonTitle, role: .destructive) {
                    clearAllEntries()
                }
                Button(L10n.t(.cancel, lang), role: .cancel) {}
            } message: {
                Text(
                    L10n.pick(
                        en: "This permanently removes all saved job metadata and raw ESC/POS payloads from this device.",
                        de: "Dadurch werden alle gespeicherten Auftragsdaten und ESC/POS-Rohdaten dauerhaft von diesem Gerät entfernt.",
                        ru: "Все сохранённые метаданные заданий и необработанные данные ESC/POS будут безвозвратно удалены с этого устройства.",
                        language: lang
                    )
                )
            }
            .onAppear {
                reloadEntries()
            }
            .refreshable {
                reloadEntries()
            }
        }
    }

    // MARK: - Subviews

    private var historyList: some View {
        List {
            if let errorMessage = appState.lastErrorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                ForEach(filteredEntries) { entry in
                    historyRow(entry)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                deleteEntry(entry)
                            } label: {
                                Label(L10n.t(.delete, lang), systemImage: "trash")
                            }
                        }
                }
                .onDelete(perform: deleteFilteredOffsets)
            } footer: {
                Text(footerSummaryText)
            }
        }
        .listStyle(.insetGrouped)
    }

    private func historyRow(_ entry: PrintHistoryEntry) -> some View {
        let isReprintingThis = reprintingID == entry.id
        let formattedSize = Self.byteCountFormatter.string(fromByteCount: Int64(entry.byteCount))
        let formattedTime = Self.timestampFormatters[lang]?.string(from: entry.timestamp)
            ?? DateFormatter.localizedString(from: entry.timestamp, dateStyle: .medium, timeStyle: .short)
        let displayTitle = entry.title.isEmpty
            ? L10n.pick(en: "Untitled Job", de: "Unbenannter Auftrag", ru: "Без названия", language: lang)
            : entry.title

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: entry.iconName.isEmpty ? "doc.text" : entry.iconName)
                .font(.body.weight(.medium))
                .foregroundStyle(.blue)
                .frame(width: 32, height: 32)
                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if !entry.modeLabel.isEmpty {
                        Text(entry.modeLabel)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                    }
                }

                if !entry.previewSnippet.isEmpty {
                    Text(entry.previewSnippet)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: 6) {
                    Text(formattedTime)
                    Text("•")
                    Text(
                        L10n.pick(
                            en: "\(entry.paperWidth.millimeterWidth)mm",
                            de: "\(entry.paperWidth.millimeterWidth) mm",
                            ru: "\(entry.paperWidth.millimeterWidth) мм",
                            language: lang
                        )
                    )
                    Text("•")
                    Text(formattedSize)
                        .monospacedDigit()
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                reprint(entry)
            } label: {
                if isReprintingThis {
                    ProgressView()
                        .controlSize(.small)
                        .frame(minWidth: 52)
                } else {
                    Text(L10n.t(.reprint, lang))
                        .font(.caption.weight(.semibold))
                }
            }
            .buttonStyle(.bordered)
            .tint(.blue)
            .controlSize(.small)
            .disabled(reprintingID != nil || appState.isPrinting)
            .padding(.top, 2)
            .accessibilityLabel(
                L10n.pick(
                    en: "Reprint \(displayTitle)",
                    de: "\(displayTitle) erneut drucken",
                    ru: "Повторить печать: \(displayTitle)",
                    language: lang
                )
            )
        }
        .padding(.vertical, 4)
    }

    // MARK: - Localized Copy Helpers

    private var clearConfirmButtonTitle: String {
        let count = entries.count
        return L10n.pick(
            en: count == 1 ? "Clear 1 Saved Job" : "Clear \(count) Saved Jobs",
            de: count == 1 ? "1 gespeicherten Auftrag löschen" : "\(count) gespeicherte Aufträge löschen",
            ru: "Удалить \(count) \(russianSavedJobAccusative(count))",
            language: lang
        )
    }

    private var footerSummaryText: String {
        let shown = filteredEntries.count
        let total = entries.count
        let limit = PrintHistoryStore.maxEntries
        return L10n.pick(
            en: "Showing \(shown) of \(total) saved job\(total == 1 ? "" : "s"). GlassPrint automatically keeps the \(limit) most recent prints.",
            de: "\(shown) von \(total) \(total == 1 ? "gespeichertem Auftrag" : "gespeicherten Aufträgen") angezeigt. GlassPrint behält automatisch die \(limit) neuesten Drucke.",
            ru: "Показано \(shown) из \(total) \(russianSavedJobGenitive(total)). GlassPrint автоматически хранит \(limit) последних заданий.",
            language: lang
        )
    }

    private func russianSavedJobAccusative(_ count: Int) -> String {
        let mod100 = count % 100
        if (11...14).contains(mod100) {
            return "сохранённых заданий"
        }
        switch count % 10 {
        case 1:
            return "сохранённое задание"
        case 2...4:
            return "сохранённых задания"
        default:
            return "сохранённых заданий"
        }
    }

    private func russianSavedJobGenitive(_ count: Int) -> String {
        let mod100 = count % 100
        if (11...14).contains(mod100) {
            return "сохранённых заданий"
        }
        if count % 10 == 1 {
            return "сохранённого задания"
        }
        return "сохранённых заданий"
    }

    // MARK: - Filtering & Actions

    private var filteredEntries: [PrintHistoryEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return entries
        }
        return entries.filter { entry in
            entry.title.localizedCaseInsensitiveContains(query) ||
                entry.modeLabel.localizedCaseInsensitiveContains(query) ||
                entry.previewSnippet.localizedCaseInsensitiveContains(query)
        }
    }

    private func reloadEntries() {
        entries = PrintHistoryStore.loadEntries()
    }

    private func reprint(_ entry: PrintHistoryEntry) {
        guard reprintingID == nil, !appState.isPrinting else {
            return
        }
        HapticEngine.impactMedium()
        reprintingID = entry.id
        Task { @MainActor in
            await appState.reprintHistoryEntry(entry)
            reprintingID = nil
            reloadEntries()
        }
    }

    private func deleteEntry(_ entry: PrintHistoryEntry) {
        HapticEngine.warning()
        PrintHistoryStore.delete(id: entry.id)
        entries.removeAll { $0.id == entry.id }
    }

    private func deleteFilteredOffsets(at offsets: IndexSet) {
        let targets = offsets.compactMap { index in
            filteredEntries.indices.contains(index) ? filteredEntries[index] : nil
        }
        guard !targets.isEmpty else {
            return
        }
        HapticEngine.warning()
        for entry in targets {
            PrintHistoryStore.delete(id: entry.id)
        }
        reloadEntries()
    }

    private func clearAllEntries() {
        HapticEngine.warning()
        PrintHistoryStore.clearAll()
        entries = []
        searchText = ""
    }
}
