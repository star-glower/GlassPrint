import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct QuickNoteEditorView: View {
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

    private static let quickChips: [QuickChip] = [
        QuickChip(id: "heading", label: "# Heading", systemImage: "textformat.size", snippet: "# Heading"),
        QuickChip(id: "task", label: "- [ ] Task", systemImage: "checklist", snippet: "- [ ] Task item"),
        QuickChip(id: "bullet", label: "- Bullet", systemImage: "list.bullet", snippet: "- Bullet point"),
        QuickChip(id: "total", label: "Total: $0.00", systemImage: "dollarsign.circle", snippet: "Total: $0.00"),
        QuickChip(id: "rule", label: "--- Rule", systemImage: "minus", snippet: "---")
    ]

    public init(note: Binding<QuickNoteModel>) {
        self._note = note
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Title")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                TextField("Note title", text: $note.title)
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
                Label("Include timestamp", systemImage: "clock")
                    .font(.subheadline.weight(.medium))
            }
            .tint(.accentColor)

            VStack(alignment: .leading, spacing: 8) {
                Text("Quick Insert")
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
                                Text("Paste")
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
                        .accessibilityLabel("Paste from clipboard")

                        ForEach(Self.quickChips) { chip in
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
                            .accessibilityLabel("Insert \(chip.label)")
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
                    Text("Body (Markdown-lite)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    Spacer()

                    if !note.body.isEmpty {
                        Button("Clear") {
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
                        Text("# Heading\n- [ ] Write a task\n- Bullet item\nTotal: $0.00")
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
                    Text("\(lineCount) \(lineCount == 1 ? "line" : "lines") · \(note.body.count) chars")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Spacer()

                    if focusedField != nil {
                        Button("Done") {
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
                Button("Done") {
                    focusedField = nil
                }
                .fontWeight(.semibold)
            }
        }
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
            clipboardHint = "Clipboard contains an image. Switch to Photo mode to paste it."
        #endif
        case .empty:
            HapticEngine.warning()
            clipboardHint = "Clipboard is empty."
        }
    }
}
