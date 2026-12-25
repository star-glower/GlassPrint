import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct QuickNoteEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Binding var note: QuickNoteModel
    @FocusState private var focusedField: Field?
    @State private var clipboardHint: String?

    private enum Field: Hashable {
        case title
        case body
    }

    private struct QuickChip: Identifiable {
        let id: String
        let label: String
        let systemImage: String
        let snippet: String
    }

    private func quickChips(for language: AppLanguage) -> [QuickChip] {
        [
            QuickChip(
                id: "heading",
                label: L10n.pick(en: "# Heading", de: "# Überschrift", ru: "# Заголовок", language: language),
                systemImage: "textformat.size",
                snippet: L10n.pick(en: "# Heading", de: "# Überschrift", ru: "# Заголовок", language: language)
            ),
            QuickChip(
                id: "task",
                label: L10n.pick(en: "- [ ] Task", de: "- [ ] Aufgabe", ru: "- [ ] Задача", language: language),
                systemImage: "checklist",
                snippet: L10n.pick(en: "- [ ] Task item", de: "- [ ] Neue Aufgabe", ru: "- [ ] Новая задача", language: language)
            ),
            QuickChip(
                id: "bullet",
                label: L10n.pick(en: "- Bullet", de: "- Punkt", ru: "- Пункт", language: language),
                systemImage: "list.bullet",
                snippet: L10n.pick(en: "- Bullet point", de: "- Listenpunkt", ru: "- Пункт списка", language: language)
            ),
            QuickChip(
                id: "total",
                label: L10n.pick(en: "Total: $0.00", de: "Gesamt: 0,00 €", ru: "Итого: 0 ₽", language: language),
                systemImage: "dollarsign.circle",
                snippet: L10n.pick(en: "Total: $0.00", de: "Gesamt: 0,00 €", ru: "Итого: 0 ₽", language: language)
            ),
            QuickChip(
                id: "rule",
                label: L10n.pick(en: "--- Rule", de: "--- Linie", ru: "--- Линия", language: language),
                systemImage: "minus",
                snippet: "---"
            )
        ]
    }

    public init(note: Binding<QuickNoteModel>) {
        self._note = note
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(L10n.pick(en: "Title", de: "Titel", ru: "Заголовок", language: lang))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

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

                TextField(
                    L10n.pick(en: "Note title", de: "Notiztitel", ru: "Заголовок заметки", language: lang),
                    text: $note.title
                )
                    .textFieldStyle(.plain)
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .focused($focusedField, equals: .title)
                    .submitLabel(.next)
                    .onSubmit {
                        focusedField = .body
                    }
            }

            Toggle(isOn: $note.includeTimestamp) {
                Label(
                    L10n.pick(en: "Include timestamp", de: "Zeitstempel einfügen", ru: "Добавить дату и время", language: lang),
                    systemImage: "clock"
                )
                    .font(.subheadline.weight(.medium))
            }
            .tint(.accentColor)

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.pick(en: "Quick Insert", de: "Schnelleinfügen", ru: "Быстрая вставка", language: lang))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            pasteFromClipboard()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.caption2.weight(.semibold))
                                Text(L10n.t(.paste, lang))
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 0.75)
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Paste from clipboard",
                                de: "Aus Zwischenablage einfügen",
                                ru: "Вставить из буфера",
                                language: lang
                            )
                        )

                        ForEach(quickChips(for: lang)) { chip in
                            Button {
                                insertSnippet(chip.snippet)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: chip.systemImage)
                                        .font(.caption2.weight(.semibold))
                                    Text(chip.label)
                                        .font(.caption.weight(.medium).monospaced())
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Color(.tertiarySystemFill), in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(
                                L10n.pick(
                                    en: "Insert \(chip.label)",
                                    de: "\(chip.label) einfügen",
                                    ru: "Вставить \(chip.label)",
                                    language: lang
                                )
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }

                if let clipboardHint {
                    Text(clipboardHint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.pick(en: "Body (Markdown-lite)", de: "Inhalt (Markdown-lite)", ru: "Текст (Markdown-lite)", language: lang))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    Spacer()

                    if !note.body.isEmpty {
                        Button(L10n.t(.clear, lang)) {
                            HapticEngine.impactLight()
                            note.body = ""
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)
                    }
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $note.body)
                        .font(.system(.callout, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 190)
                        .focused($focusedField, equals: .body)

                    if note.body.isEmpty {
                        Text(
                            L10n.pick(
                                en: "# Heading\n- [ ] Write a task\n- Bullet item\nTotal: $0.00",
                                de: "# Überschrift\n- [ ] Aufgabe schreiben\n- Listenpunkt\nGesamt: 0,00 €",
                                ru: "# Заголовок\n- [ ] Написать задачу\n- Пункт списка\nИтого: 0 ₽",
                                language: lang
                            )
                        )
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            focusedField == .body ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                            lineWidth: focusedField == .body ? 1.25 : 0.75
                        )
                )

                HStack {
                    Text(counterLabel)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Spacer()

                    if focusedField != nil {
                        Button(L10n.t(.done, lang)) {
                            focusedField = nil
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(L10n.t(.done, lang)) {
                    focusedField = nil
                }
                .fontWeight(.semibold)
            }
        }
    }

    private var counterLabel: String {
        L10n.pick(
            en: "\(lineCount) \(lineCount == 1 ? "line" : "lines") · \(note.body.count) chars",
            de: "\(lineCount) \(lineCount == 1 ? "Zeile" : "Zeilen") · \(note.body.count) Zeichen",
            ru: "\(lineCount) стр. · \(note.body.count) симв.",
            language: lang
        )
    }

    private var lineCount: Int {
        guard !note.body.isEmpty else { return 0 }
        return note.body.split(separator: "\n", omittingEmptySubsequences: false).count
    }

    private func insertSnippet(_ snippet: String) {
        HapticEngine.impactLight()
        clipboardHint = nil
        if note.body.isEmpty {
            note.body = snippet
        } else if note.body.hasSuffix("\n") {
            note.body.append(snippet)
        } else {
            note.body.append("\n\(snippet)")
        }
        focusedField = .body
    }

    private func pasteFromClipboard() {
        switch ClipboardPrintHelper.inspectClipboard() {
        case .text(let text):
            insertSnippet(text)
        case .url(let url):
            insertSnippet(url.absoluteString)
        #if canImport(UIKit)
        case .image:
            HapticEngine.warning()
            clipboardHint = L10n.pick(
                en: "Clipboard contains an image. Switch to Photo mode to paste it.",
                de: "Zwischenablage enthält ein Bild. Für das Einfügen in den Fotomodus wechseln.",
                ru: "В буфере изображение. Перейдите в режим «Фото», чтобы вставить его.",
                language: lang
            )
        #endif
        case .empty:
            HapticEngine.warning()
            clipboardHint = L10n.pick(
                en: "Clipboard is empty.",
                de: "Zwischenablage ist leer.",
                ru: "Буфер обмена пуст.",
                language: lang
            )
        }
    }
}
