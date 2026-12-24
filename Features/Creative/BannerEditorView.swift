import SwiftUI
import UIKit

public struct BannerEditorView: View {
    @Binding private var document: BannerDocument
    private let paperWidth: PaperWidth
    @Binding private var bitmapPreview: UIImage?

    @FocusState private var focusedField: Field?
    @State private var isRendering = false

    private enum Field: Hashable {
        case text
        case subtitle
    }

    private struct BannerPreset: Identifiable {
        let id: String
        let text: String
        let subtitle: String
        let decoration: BannerDecoration
        let invertColors: Bool
        let systemImage: String
    }

    private static let presets: [BannerPreset] = [
        BannerPreset(
            id: "open",
            text: "OPEN",
            subtitle: "COME ON IN",
            decoration: .stars,
            invertColors: false,
            systemImage: "door.left.hand.open"
        ),
        BannerPreset(
            id: "welcome",
            text: "WELCOME",
            subtitle: "GLAD YOU ARE HERE",
            decoration: .clean,
            invertColors: false,
            systemImage: "hand.wave"
        ),
        BannerPreset(
            id: "happy-birthday",
            text: "HAPPY BIRTHDAY",
            subtitle: "CELEBRATE TODAY",
            decoration: .stars,
            invertColors: false,
            systemImage: "birthday.cake"
        ),
        BannerPreset(
            id: "fresh-coffee",
            text: "FRESH COFFEE",
            subtitle: "HOT & READY NOW",
            decoration: .stripes,
            invertColors: false,
            systemImage: "cup.and.saucer"
        ),
        BannerPreset(
            id: "sold-out",
            text: "SOLD OUT",
            subtitle: "BACK TOMORROW",
            decoration: .checkered,
            invertColors: true,
            systemImage: "exclamationmark.octagon"
        ),
        BannerPreset(
            id: "wifi-inside",
            text: "WIFI INSIDE",
            subtitle: "ASK FOR GUEST KEY",
            decoration: .arrows,
            invertColors: false,
            systemImage: "wifi"
        )
    ]

    private struct RecomputeKey: Equatable {
        let document: BannerDocument
        let paperWidth: PaperWidth
    }

    private var recomputeKey: RecomputeKey {
        RecomputeKey(document: document, paperWidth: paperWidth)
    }

    public init(
        document: Binding<BannerDocument>,
        paperWidth: PaperWidth,
        bitmapPreview: Binding<UIImage?>
    ) {
        self._document = document
        self.paperWidth = paperWidth
        self._bitmapPreview = bitmapPreview
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            presetsCard
            copyCard
            styleCard
        }
        .task(id: recomputeKey) {
            await updatePreview()
        }
    }

    // MARK: - Quick Presets

    private var presetsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Quick Presets")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                statusBadge
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.presets) { preset in
                        let isSelected = document.text.trimmingCharacters(in: .whitespacesAndNewlines)
                            .caseInsensitiveCompare(preset.text) == .orderedSame
                        Button {
                            applyPreset(preset)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: preset.systemImage)
                                    .font(.caption.weight(.semibold))
                                Text(preset.text)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(
                                        isSelected
                                            ? Color.accentColor.opacity(0.14)
                                            : Color(.tertiarySystemFill)
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                                        lineWidth: isSelected ? 1.25 : 0.75
                                    )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityLabel("Apply \(preset.text) banner preset")
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    @ViewBuilder
    private var statusBadge: some View {
        if document.orientation == .stacked {
            Text("Stacked · \(paperWidth.charactersPerLineFontA) cols")
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
        } else if isRendering {
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                Text("Rendering")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        } else if let preview = bitmapPreview {
            Text("\(Int(preview.size.width))×\(Int(preview.size.height)) dots")
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
        } else {
            Text("\(paperWidth.millimeterWidth)mm · \(paperWidth.dotWidth) dots")
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Banner Text & Subtitle

    private var copyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Banner Text")
                    .font(.subheadline.weight(.semibold))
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

            VStack(alignment: .leading, spacing: 6) {
                Text("Headline")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                HStack(spacing: 8) {
                    TextField("OPEN, WELCOME, HAPPY BIRTHDAY...", text: $document.text)
                        .textFieldStyle(.plain)
                        .font(.body.weight(.semibold))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .text)
                        .submitLabel(.next)
                        .onSubmit {
                            focusedField = .subtitle
                        }

                    if !document.text.isEmpty {
                        Button {
                            HapticEngine.impactLight()
                            document.text = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear banner text")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(fieldBackground(isFocused: focusedField == .text))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Subtitle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                HStack(spacing: 8) {
                    TextField("Optional tagline below banner", text: $document.subtitle)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .subtitle)
                        .submitLabel(.done)
                        .onSubmit {
                            focusedField = nil
                        }

                    if !document.subtitle.isEmpty {
                        Button {
                            HapticEngine.impactLight()
                            document.subtitle = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear subtitle")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(fieldBackground(isFocused: focusedField == .subtitle))
            }

            let trimmedCount = document.text.trimmingCharacters(in: .whitespacesAndNewlines).count
            Text(
                trimmedCount > 24 && document.orientation == .sideways
                    ? "\(trimmedCount) chars · Sideways length is capped to keep printing crisp and fast."
                    : "\(trimmedCount) \(trimmedCount == 1 ? "character" : "characters")"
            )
            .font(.caption2.monospacedDigit())
            .foregroundStyle(trimmedCount > 24 && document.orientation == .sideways ? .orange : .secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Orientation, Decoration & Inversion

    private var styleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Orientation")
                    .font(.subheadline.weight(.semibold))

                Picker("Orientation", selection: $document.orientation) {
                    ForEach(BannerOrientation.allCases) { orientation in
                        Text(orientationLabel(for: orientation))
                            .tag(orientation)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: document.orientation) { _, _ in
                    HapticEngine.impactLight()
                }

                Text(orientationHint(for: document.orientation))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Decoration")
                    .font(.subheadline.weight(.semibold))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(BannerDecoration.allCases) { decoration in
                            let isSelected = document.decoration == decoration
                            Button {
                                guard document.decoration != decoration else { return }
                                HapticEngine.impactLight()
                                document.decoration = decoration
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: decorationIcon(for: decoration))
                                        .font(.caption.weight(.semibold))
                                    Text(decorationLabel(for: decoration))
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? Color.white : .primary)
                                .padding(.horizontal, 12)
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
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Divider()

            Toggle(isOn: $document.invertColors) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Invert Colors", systemImage: "circle.righthalf.filled")
                        .font(.subheadline.weight(.medium))
                    Text("White on Black thermal ribbon style.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(.accentColor)
            .onChange(of: document.invertColors) { _, _ in
                HapticEngine.impactLight()
            }
        }
        .padding(14)
        .background(cardSurface)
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

    // MARK: - Helpers & Rendering

    private func applyPreset(_ preset: BannerPreset) {
        HapticEngine.impactLight()
        focusedField = nil
        document.text = preset.text
        document.subtitle = preset.subtitle
        document.decoration = preset.decoration
        document.invertColors = preset.invertColors
    }

    private func orientationLabel(for orientation: BannerOrientation) -> String {
        switch orientation {
        case .sideways: "Sideways"
        case .stacked: "Stacked"
        }
    }

    private func orientationHint(for orientation: BannerOrientation) -> String {
        switch orientation {
        case .sideways:
            "Rotates giant pixel-crisp lettering 90° to fill the full \(paperWidth.millimeterWidth)mm thermal roll width."
        case .stacked:
            "Prints oversized vertical poster lines using native scaled thermal typography."
        }
    }

    private func decorationLabel(for decoration: BannerDecoration) -> String {
        switch decoration {
        case .clean: "Clean"
        case .stars: "Stars"
        case .stripes: "Stripes"
        case .checkered: "Checkered"
        case .arrows: "Arrows"
        }
    }

    private func decorationIcon(for decoration: BannerDecoration) -> String {
        switch decoration {
        case .clean: "rectangle"
        case .stars: "sparkles"
        case .stripes: "line.3.horizontal"
        case .checkered: "checkerboard.rectangle"
        case .arrows: "chevron.right.2"
        }
    }

    private func updatePreview() async {
        guard document.orientation == .sideways else {
            bitmapPreview = nil
            isRendering = false
            return
        }

        let snapshot = document
        let width = paperWidth
        let shouldDebounce = bitmapPreview != nil

        isRendering = true

        if shouldDebounce {
            do {
                try await Task.sleep(for: .milliseconds(80))
            } catch {
                return
            }
        }

        guard !Task.isCancelled else { return }

        let renderedImage = await Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return nil as UIImage? }
            let bitmap = ThermalBannerEngine.renderSidewaysBitmap(
                document: snapshot,
                paperWidth: width
            )
            guard !Task.isCancelled else { return nil as UIImage? }
            return UIImageRasterBridge.makePreviewImage(from: bitmap)
        }.value

        guard !Task.isCancelled,
              document == snapshot,
              paperWidth == width else {
            return
        }

        bitmapPreview = renderedImage
        isRendering = false
    }
}
