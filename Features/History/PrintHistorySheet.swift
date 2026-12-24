import SwiftUI

/// Native history sheet listing recent ESC/POS print jobs with search, swipe-to-delete,
/// confirmation-guarded clearing, and one-tap reprinting.
/// Follows Liquid Glass hierarchy rules: no glass effects on scrolling `List` rows.
public struct PrintHistorySheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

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

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    public init() {}

    public var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView(
                        "No Print History",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Printed receipts, labels, and creative jobs appear here for one-tap reprinting. Up to \(PrintHistoryStore.maxEntries) recent jobs are kept on this device.")
                    )
                } else if filteredEntries.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    historyList
                }
            }
            .navigationTitle("Print History")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                prompt: "Search title, mode, or snippet"
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Clear All", role: .destructive) {
                        showClearConfirmation = true
                    }
                    .disabled(entries.isEmpty || appState.isPrinting || reprintingID != nil)
                }
            }
            .confirmationDialog(
                "Clear All Print History?",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("Clear \(entries.count) Saved Job\(entries.count == 1 ? "" : "s")", role: .destructive) {
                    clearAllEntries()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently removes all saved job metadata and raw ESC/POS payloads from this device.")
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
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
                .onDelete(perform: deleteFilteredOffsets)
            } footer: {
                Text("Showing \(filteredEntries.count) of \(entries.count) saved job\(entries.count == 1 ? "" : "s"). GlassPrint automatically keeps the \(PrintHistoryStore.maxEntries) most recent prints.")
            }
        }
        .listStyle(.insetGrouped)
    }

    private func historyRow(_ entry: PrintHistoryEntry) -> some View {
        let isReprintingThis = reprintingID == entry.id
        let formattedSize = Self.byteCountFormatter.string(fromByteCount: Int64(entry.byteCount))
        let formattedTime = Self.timestampFormatter.string(from: entry.timestamp)

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: entry.iconName.isEmpty ? "doc.text" : entry.iconName)
                .font(.body.weight(.medium))
                .foregroundStyle(.blue)
                .frame(width: 32, height: 32)
                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.title.isEmpty ? "Untitled Job" : entry.title)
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
                    Text("\(entry.paperWidth.millimeterWidth)mm")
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
                    Text("Reprint")
                        .font(.caption.weight(.semibold))
                }
            }
            .buttonStyle(.bordered)
            .tint(.blue)
            .controlSize(.small)
            .disabled(reprintingID != nil || appState.isPrinting)
            .padding(.top, 2)
            .accessibilityLabel("Reprint \(entry.title)")
        }
        .padding(.vertical, 4)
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
