import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

public enum ThermalPreviewContent: Sendable {
    case note(title: String, body: String, includeTimestamp: Bool)
    case photo(image: UIImage?, caption: String, showBorderFrame: Bool)
    case qrLabel(
        headline: String,
        subtitle: String,
        qrPayload: String?,
        barcodePayload: String?,
        barcodeSymbology: BarcodeSymbology,
        footer: String
    )
    case template(ReceiptTemplateDocument)
    case drawing(image: UIImage?, title: String)
    case banner(document: BannerDocument, bitmapImage: UIImage?)
    case puzzle(puzzle: GeneratedPuzzle, includeSolution: Bool)
    case calendarFun(lines: [String], title: String, subtitle: String)
    case importedFile(
        fileName: String,
        isPDF: Bool,
        previewImage: UIImage?,
        textContent: String,
        pageSummary: String
    )
    case label(ThermalLabelDocument)
    case trivia(TriviaCard, includeAnswerFold: Bool)
    case wouldYouRather(ConversationPrompt)
}

public struct ThermalPaperPreview: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appLanguage) private var lang

    private let paperWidth: PaperWidth
    private let content: ThermalPreviewContent

    public init(paperWidth: PaperWidth, content: ThermalPreviewContent) {
        self.paperWidth = paperWidth
        self.content = content
    }

    // MARK: - Cached Static Assets

    // Timestamp formatting is serialized through TimestampFormatterCache (NSLock).

    @MainActor
    private static let paperGrainTile: UIImage = {
        let size = 64
        let bytesPerRow = size * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * size)
        var seed: UInt64 = 0x51A7_9E3D_42C1_B8F5

        for index in 0..<(size * size) {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let bucket = (seed >> 56) & 0xFF
            let offset = index * 4
            if bucket < 26 {
                // Subtle dark paper fiber (~10% coverage, ~2.7% opacity).
                pixels[offset] = 0
                pixels[offset + 1] = 0
                pixels[offset + 2] = 0
                pixels[offset + 3] = 7
            } else if bucket > 229 {
                // Subtle warm highlight speck (~10% coverage, ~35% opacity premultiplied).
                pixels[offset] = 90
                pixels[offset + 1] = 90
                pixels[offset + 2] = 90
                pixels[offset + 3] = 90
            }
        }

        let cgImage: CGImage? = pixels.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: baseAddress,
                      width: size,
                      height: size,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else {
                return nil
            }
            return context.makeImage()
        }

        guard let cgImage else {
            return UIImage()
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }()

    // MARK: - Paper Metrics & Palette

    private var idealPaperWidth: CGFloat {
        paperWidth == .mm80 ? 332 : 242
    }

    private var horizontalPadding: CGFloat {
        paperWidth == .mm80 ? 18 : 13
    }

    private var printableWidth: CGFloat {
        idealPaperWidth - (horizontalPadding * 2)
    }

    private var columns: Int {
        paperWidth.charactersPerLineFontA
    }

    private var baseFontSize: CGFloat {
        max(8.6, min(10.6, printableWidth / (CGFloat(columns) * 0.605)))
    }

    private var thermalInk: Color {
        Color(red: 0.11, green: 0.12, blue: 0.14)
    }

    private var secondaryInk: Color {
        Color(red: 0.28, green: 0.30, blue: 0.33)
    }

    private var paperLightInk: Color {
        Color(red: 0.99, green: 0.985, blue: 0.97)
    }

    private let toothHeight: CGFloat = 5.5

    // MARK: - Body

    public var body: some View {
        VStack(spacing: 10) {
            paperSheet
                .frame(maxWidth: idealPaperWidth)

            Text(
                L10n.pick(
                    en: "\(paperWidth.millimeterWidth)mm · \(paperWidth.dotWidth) dots · \(columns) cols",
                    de: "\(paperWidth.millimeterWidth) mm · \(paperWidth.dotWidth) Punkte · \(columns) Sp.",
                    ru: "\(paperWidth.millimeterWidth) мм · \(paperWidth.dotWidth) тчк · \(columns) симв.",
                    language: lang
                )
            )
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary.opacity(0.8))
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }

    private var paperSheet: some View {
        let shape = TearOffPaperShape(toothWidth: 10, toothHeight: toothHeight)

        return VStack(alignment: .leading, spacing: 0) {
            receiptBody
                .padding(.horizontal, horizontalPadding)
                .padding(.top, toothHeight + 20)
                .padding(.bottom, toothHeight + 24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(thermalInk)
        .background {
            shape
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.992, green: 0.988, blue: 0.973),
                            Color(red: 0.980, green: 0.973, blue: 0.949),
                            Color(red: 0.961, green: 0.950, blue: 0.918)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    paperGrainOverlay
                        .clipShape(shape)
                }
                .overlay {
                    LinearGradient(
                        colors: [
                            .black.opacity(0.035),
                            .clear,
                            .clear,
                            .black.opacity(0.035)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .clipShape(shape)
                }
                .overlay {
                    shape.stroke(
                        Color.black.opacity(colorScheme == .dark ? 0.16 : 0.08),
                        lineWidth: 0.6
                    )
                }
        }
        .compositingGroup()
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.44 : 0.16),
            radius: colorScheme == .dark ? 18 : 13,
            x: 0,
            y: 8
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            L10n.pick(
                en: "Thermal receipt preview, \(paperWidth.millimeterWidth) millimeter paper",
                de: "Thermobon-Vorschau, \(paperWidth.millimeterWidth)-Millimeter-Papier",
                ru: "Предпросмотр термочека, бумага \(paperWidth.millimeterWidth) мм",
                language: lang
            )
        )
    }

    private var paperGrainOverlay: some View {
        Image(uiImage: Self.paperGrainTile)
            .resizable(resizingMode: .tile)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var receiptBody: some View {
        switch content {
        case let .note(title, body, includeTimestamp):
            notePreview(title: title, body: body, includeTimestamp: includeTimestamp)
        case let .photo(image, caption, showBorderFrame):
            photoPreview(image: image, caption: caption, showBorderFrame: showBorderFrame)
        case let .qrLabel(headline, subtitle, qrPayload, barcodePayload, barcodeSymbology, footer):
            qrLabelPreview(
                headline: headline,
                subtitle: subtitle,
                qrPayload: qrPayload,
                barcodePayload: barcodePayload,
                barcodeSymbology: barcodeSymbology,
                footer: footer
            )
        case let .template(document):
            templatePreview(document: document)
        case let .drawing(image, title):
            drawingPreview(image: image, title: title)
        case let .banner(document, bitmapImage):
            bannerPreview(document: document, bitmapImage: bitmapImage)
        case let .puzzle(puzzle, includeSolution):
            puzzlePreview(puzzle: puzzle, includeSolution: includeSolution)
        case let .calendarFun(lines, title, subtitle):
            calendarFunPreview(lines: lines, title: title, subtitle: subtitle)
        case let .importedFile(fileName, isPDF, previewImage, textContent, pageSummary):
            importedFilePreview(
                fileName: fileName,
                isPDF: isPDF,
                previewImage: previewImage,
                textContent: textContent,
                pageSummary: pageSummary
            )
        case let .label(document):
            labelPreview(document)
        case let .trivia(card, includeAnswerFold):
            triviaPreview(card, includeAnswerFold: includeAnswerFold)
        case let .wouldYouRather(prompt):
            wouldYouRatherPreview(prompt)
        }
    }

    // MARK: - Note Preview

    @ViewBuilder
    private func notePreview(title: String, body: String, includeTimestamp: Bool) -> some View {
        let blocks = TextLayoutEngine.parseMarkdownLite(body)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 5) {
            if !trimmedTitle.isEmpty {
                Text(trimmedTitle.uppercased())
                    .font(.system(size: baseFontSize + 5, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 2)
            }

            if includeTimestamp {
                timestampLine
                    .padding(.bottom, 2)
            }

            if !trimmedTitle.isEmpty || includeTimestamp {
                ruleText()
                    .padding(.vertical, 2)
            }

            if blocks.isEmpty {
                Text(
                    L10n.pick(
                        en: "Type a note to see a live thermal preview.",
                        de: "Notiz eingeben, um die Live-Vorschau zu sehen.",
                        ru: "Введите заметку, чтобы увидеть предпросмотр.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 16)
            } else {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    markdownBlockView(block)
                }
            }
        }
    }

    @ViewBuilder
    private func markdownBlockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case let .heading(text):
            Text(text)
                .font(.system(size: baseFontSize + 2.5, weight: .bold, design: .monospaced))
                .padding(.top, 4)
        case let .boldLine(text):
            Text(text)
                .font(.system(size: baseFontSize, weight: .bold, design: .monospaced))
        case let .paragraph(text):
            Text(text)
                .font(.system(size: baseFontSize, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
        case let .checklistItem(text, isChecked):
            HStack(alignment: .top, spacing: 4) {
                Text(isChecked ? "[X]" : "[ ]")
                    .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                Text(text)
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .strikethrough(isChecked, color: thermalInk.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
        case let .bulletItem(text):
            HStack(alignment: .top, spacing: 4) {
                Text("•")
                    .font(.system(size: baseFontSize, weight: .bold, design: .monospaced))
                Text(text)
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
            }
        case let .keyValue(left, right):
            Text(TextLayoutEngine.formatColumns(left: left, right: right, totalColumns: columns))
                .font(.system(size: baseFontSize, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        case .divider:
            ruleText()
                .padding(.vertical, 1)
        case .blankLine:
            Spacer()
                .frame(height: 6)
        }
    }

    // MARK: - Photo Preview

    @ViewBuilder
    private func photoPreview(image: UIImage?, caption: String, showBorderFrame: Bool) -> some View {
        let trimmedCaption = caption.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 10) {
            if let image {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .blendMode(.multiply)
                    .padding(showBorderFrame ? 6 : 0)
                    .overlay {
                        if showBorderFrame {
                            Rectangle()
                                .strokeBorder(thermalInk, lineWidth: 1.5)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Dithered thermal image preview",
                            de: "Gerasterte Thermobild-Vorschau",
                            ru: "Предпросмотр растрового термоизображения",
                            language: lang
                        )
                    )
            } else {
                dashedPlaceholder(
                    systemImage: "photo.on.rectangle.angled",
                    title: L10n.pick(
                        en: "SELECT A PHOTO",
                        de: "FOTO AUSWÄHLEN",
                        ru: "ВЫБЕРИТЕ ФОТО",
                        language: lang
                    ),
                    subtitle: L10n.pick(
                        en: "1-bit dithered preview\nrenders here at \(paperWidth.dotWidth) dots.",
                        de: "1-Bit-Rastervorschau\nwird mit \(paperWidth.dotWidth) Punkten gerendert.",
                        ru: "1-битный предпросмотр\nв ширину \(paperWidth.dotWidth) тчк.",
                        language: lang
                    )
                )
            }

            if !trimmedCaption.isEmpty {
                ruleText()
                Text(trimmedCaption)
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Drawing Preview

    @ViewBuilder
    private func drawingPreview(image: UIImage?, title: String) -> some View {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 8) {
            if !trimmedTitle.isEmpty {
                Text(trimmedTitle.uppercased())
                    .font(.system(size: baseFontSize + 4.5, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                ruleText()
            }

            if let image {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .blendMode(.multiply)
                    .overlay {
                        Rectangle()
                            .strokeBorder(thermalInk.opacity(0.16), lineWidth: 0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Freehand drawing thermal preview",
                            de: "Freihandzeichnung-Thermovorschau",
                            ru: "Предпросмотр рисунка для печати",
                            language: lang
                        )
                    )
            } else {
                dashedPlaceholder(
                    systemImage: "scribble.variable",
                    title: L10n.pick(
                        en: "DRAW SOMETHING",
                        de: "ETWAS ZEICHNEN",
                        ru: "НАРИСУЙТЕ ЧТО-НИБУДЬ",
                        language: lang
                    ),
                    subtitle: L10n.pick(
                        en: "Freehand ink renders crisp\nat \(paperWidth.dotWidth) dots.",
                        de: "Freihandlinien erscheinen scharf\nmit \(paperWidth.dotWidth) Punkten.",
                        ru: "Штрихи рисуются чётко\nв ширину \(paperWidth.dotWidth) тчк.",
                        language: lang
                    )
                )
            }
        }
    }

    // MARK: - Banner Preview

    @ViewBuilder
    private func bannerPreview(document: BannerDocument, bitmapImage: UIImage?) -> some View {
        let fallbackTitle = L10n.pick(en: "BANNER", de: "BANNER", ru: "БАННЕР", language: lang)
        let trimmedText = document.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayText = trimmedText.isEmpty ? fallbackTitle : trimmedText.uppercased()
        let trimmedSubtitle = document.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)

        if document.orientation == .sideways, let bitmapImage {
            VStack(spacing: 8) {
                Image(uiImage: bitmapImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .blendMode(.multiply)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Sideways thermal banner preview for \(displayText)",
                            de: "Querbanner-Thermovorschau für \(displayText)",
                            ru: "Предпросмотр горизонтального баннера: \(displayText)",
                            language: lang
                        )
                    )

                ruleText()

                let flags = document.invertColors
                    ? L10n.pick(en: " · INVERTED", de: " · INVERTIERT", ru: " · ИНВЕРСИЯ", language: lang)
                    : ""
                let orientationTag = L10n.pick(en: "SIDEWAYS", de: "QUER", ru: "ГОРИЗ.", language: lang)
                Text("\(orientationTag) · \(document.decoration.displayName(for: lang).uppercased())\(flags)")
                    .font(.system(size: baseFontSize - 1.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        } else {
            let fg = document.invertColors ? paperLightInk : thermalInk
            let subFg = document.invertColors ? paperLightInk.opacity(0.85) : secondaryInk
            let bg = document.invertColors ? thermalInk : Color.clear
            let stackedLines = bannerStackedLines(from: displayText, fallback: fallbackTitle)

            VStack(spacing: 8) {
                bannerDecorationBand(document.decoration, color: fg)

                VStack(spacing: 2) {
                    ForEach(Array(stackedLines.enumerated()), id: \.offset) { _, word in
                        Text(word)
                            .font(.system(size: baseFontSize + 19, weight: .black, design: .monospaced))
                            .foregroundStyle(fg)
                            .lineLimit(1)
                            .minimumScaleFactor(0.35)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 8)

                if !trimmedSubtitle.isEmpty {
                    Text(trimmedSubtitle.uppercased())
                        .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                        .foregroundStyle(subFg)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }

                bannerDecorationBand(document.decoration, color: fg)

                if document.orientation == .sideways {
                    Text(
                        L10n.pick(
                            en: "RENDERING SIDEWAYS STRIP…",
                            de: "QUERBANNER WIRD GERENDERT…",
                            ru: "ПОДГОТОВКА ЛЕНТЫ…",
                            language: lang
                        )
                    )
                        .font(.system(size: baseFontSize - 1.8, design: .monospaced))
                        .foregroundStyle(subFg)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, document.invertColors ? 10 : 0)
            .padding(.vertical, document.invertColors ? 12 : 4)
            .frame(maxWidth: .infinity)
            .background(bg)
            .accessibilityLabel(
                L10n.pick(
                    en: "\(document.orientation.displayName(for: lang)) banner preview for \(displayText)",
                    de: "\(document.orientation.displayName(for: lang))-Banner-Vorschau für \(displayText)",
                    ru: "Предпросмотр баннера (\(document.orientation.displayName(for: lang))): \(displayText)",
                    language: lang
                )
            )
        }
    }

    private func bannerStackedLines(from text: String, fallback: String) -> [String] {
        let explicit = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if explicit.count > 1 {
            return explicit
        }
        let words = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        return words.isEmpty ? [fallback] : words
    }

    @ViewBuilder
    private func bannerDecorationBand(_ decoration: BannerDecoration, color: Color) -> some View {
        switch decoration {
        case .clean:
            Rectangle()
                .fill(color.opacity(0.28))
                .frame(height: 1)
                .accessibilityHidden(true)
        case .stars:
            Text(repeatingPattern("* ", targetLength: max(8, columns - 4)))
                .font(.system(size: baseFontSize + 1, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        case .stripes:
            VStack(spacing: 3) {
                Rectangle().fill(color).frame(height: 3)
                Rectangle().fill(color).frame(height: 1.5)
                Rectangle().fill(color).frame(height: 3)
            }
            .accessibilityHidden(true)
        case .checkered:
            CheckeredBandShape(squareSize: 6)
                .fill(color)
                .frame(height: 12)
                .accessibilityHidden(true)
        case .arrows:
            Text(repeatingPattern(">>> ", targetLength: max(8, columns - 4)))
                .font(.system(size: baseFontSize + 1, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Puzzle Preview

    @ViewBuilder
    private func puzzlePreview(puzzle: GeneratedPuzzle, includeSolution: Bool) -> some View {
        let gridFontSize = fittedMonospacedFontSize(
            for: puzzle.puzzleLines,
            maxSize: baseFontSize,
            minSize: 5.8
        )
        let sections = splitOnScissorLines(puzzle.puzzleLines)

        VStack(alignment: .leading, spacing: 6) {
            Text(puzzle.title.uppercased())
                .font(.system(size: baseFontSize + 4.5, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

            if !puzzle.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(puzzle.subtitle)
                    .font(.system(size: baseFontSize - 0.4, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            ruleText(character: "=")

            VStack(alignment: .center, spacing: 6) {
                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    switch section {
                    case let .lines(block):
                        Text(block.joined(separator: "\n"))
                            .font(.system(size: gridFontSize, weight: .medium, design: .monospaced))
                            .lineSpacing(1.5)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .fixedSize(horizontal: false, vertical: true)
                    case let .scissorDivider(rawLine):
                        scissorDividerView(label: cleanedScissorLabel(from: rawLine))
                    }
                }
            }
            .accessibilityLabel(
                L10n.pick(
                    en: "\(puzzle.title) puzzle grid",
                    de: "Rätselgitter: \(puzzle.title)",
                    ru: "Сетка головоломки: \(puzzle.title)",
                    language: lang
                )
            )

            if !puzzle.hintLines.isEmpty {
                ruleText()
                Text(puzzle.hintLines.joined(separator: "\n"))
                    .font(.system(size: max(7.0, baseFontSize - 0.6), design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .lineSpacing(1.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if includeSolution && !puzzle.solutionLines.isEmpty {
                let solutionFontSize = fittedMonospacedFontSize(
                    for: puzzle.solutionLines,
                    maxSize: max(6.8, baseFontSize - 1.2),
                    minSize: 5.6
                )

                ruleText(character: "-")
                    .padding(.top, 4)

                Text(
                    L10n.pick(
                        en: "CUT · ANSWER KEY (UPSIDE DOWN)",
                        de: "ABTRENNEN · LÖSUNG (ÜBER KOPF)",
                        ru: "ОТРЕЗАТЬ · ОТВЕТЫ (ПЕРЕВЁРНУТО)",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize - 2, weight: .semibold, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .center)

                Text(puzzle.solutionLines.joined(separator: "\n"))
                    .font(.system(size: solutionFontSize, design: .monospaced))
                    .foregroundStyle(thermalInk.opacity(0.88))
                    .lineSpacing(1.2)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .fixedSize(horizontal: false, vertical: true)
                    .rotationEffect(.degrees(180))
                    .padding(.vertical, 4)
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Answer key, rotated upside down",
                            de: "Lösung, auf dem Kopf gedreht",
                            ru: "Ответы, перевёрнуты вверх ногами",
                            language: lang
                        )
                    )
            }
        }
    }

    // MARK: - Calendar & Fun Preview

    @ViewBuilder
    private func calendarFunPreview(lines: [String], title: String, subtitle: String) -> some View {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let bodyFontSize = fittedMonospacedFontSize(for: lines, maxSize: baseFontSize, minSize: 6.4)

        VStack(alignment: .leading, spacing: 6) {
            if !trimmedTitle.isEmpty {
                Text(trimmedTitle.uppercased())
                    .font(.system(size: baseFontSize + 4.5, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if !trimmedSubtitle.isEmpty {
                Text(trimmedSubtitle)
                    .font(.system(size: baseFontSize - 0.4, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if !trimmedTitle.isEmpty || !trimmedSubtitle.isEmpty {
                ruleText(character: "=")
            }

            if lines.isEmpty {
                Text(
                    L10n.pick(
                        en: "Nothing to preview yet.",
                        de: "Noch nichts anzuzeigen.",
                        ru: "Пока нечего показать.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 16)
            } else {
                Text(lines.joined(separator: "\n"))
                    .font(.system(size: bodyFontSize, design: .monospaced))
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Imported File Preview

    @ViewBuilder
    private func importedFilePreview(
        fileName: String,
        isPDF: Bool,
        previewImage: UIImage?,
        textContent: String,
        pageSummary: String
    ) -> some View {
        let trimmedName = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSummary = pageSummary.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: isPDF ? "doc.richtext" : "doc.plaintext")
                        .font(.system(size: baseFontSize + 1, weight: .semibold))
                    Text(
                        trimmedName.isEmpty
                            ? (
                                isPDF
                                    ? L10n.pick(en: "PDF DOCUMENT", de: "PDF-DOKUMENT", ru: "ДОКУМЕНТ PDF", language: lang)
                                    : L10n.pick(en: "TEXT DOCUMENT", de: "TEXTDOKUMENT", ru: "ТЕКСТОВЫЙ ДОКУМЕНТ", language: lang)
                            )
                            : trimmedName
                    )
                        .font(.system(size: baseFontSize + 1.2, weight: .bold, design: .monospaced))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)

                if !trimmedSummary.isEmpty {
                    Text(trimmedSummary)
                        .font(.system(size: baseFontSize - 0.8, design: .monospaced))
                        .foregroundStyle(secondaryInk)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }

            ruleText(character: "=")

            if isPDF {
                if let previewImage {
                    Image(uiImage: previewImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .blendMode(.multiply)
                        .overlay {
                            Rectangle()
                                .strokeBorder(thermalInk.opacity(0.24), lineWidth: 1)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Dithered PDF preview for \(trimmedName)",
                                de: "Gerasterte PDF-Vorschau für \(trimmedName)",
                                ru: "Предпросмотр PDF: \(trimmedName)",
                                language: lang
                            )
                        )
                } else {
                    dashedPlaceholder(
                        systemImage: "doc.richtext",
                        title: trimmedName.isEmpty
                            ? L10n.pick(en: "SELECT A PDF", de: "PDF AUSWÄHLEN", ru: "ВЫБЕРИТЕ PDF", language: lang)
                            : L10n.pick(en: "PDF READY", de: "PDF BEREIT", ru: "PDF ГОТОВ", language: lang),
                        subtitle: trimmedName.isEmpty
                            ? L10n.pick(
                                en: "Import a PDF to preview\ndithered thermal pages.",
                                de: "PDF importieren, um gerasterte\nThermoseiten zu sehen.",
                                ru: "Импортируйте PDF для\nпредпросмотра страниц.",
                                language: lang
                            )
                            : L10n.pick(
                                en: "Dithered page preview\nwill render at \(paperWidth.dotWidth) dots.",
                                de: "Gerasterte Seitenvorschau\nmit \(paperWidth.dotWidth) Punkten.",
                                ru: "Предпросмотр страницы\nв ширину \(paperWidth.dotWidth) тчк.",
                                language: lang
                            )
                    )
                }
            } else {
                let trimmedText = textContent.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmedText.isEmpty {
                    dashedPlaceholder(
                        systemImage: "doc.plaintext",
                        title: L10n.pick(
                            en: "SELECT A TEXT FILE",
                            de: "TEXTDATEI AUSWÄHLEN",
                            ru: "ВЫБЕРИТЕ ТЕКСТОВЫЙ ФАЙЛ",
                            language: lang
                        ),
                        subtitle: L10n.pick(
                            en: "TXT, RTF, JSON, and CSV files\nwrap to \(columns) columns.",
                            de: "TXT-, RTF-, JSON- und CSV-Dateien\nwerden auf \(columns) Spalten umbrochen.",
                            ru: "Файлы TXT, RTF, JSON и CSV\nформатируются по \(columns) симв.",
                            language: lang
                        )
                    )
                } else {
                    let previewCharCap = 2400
                    let previewLineCap = 48
                    let wasCharTruncated = trimmedText.count > previewCharCap
                    let excerpt = wasCharTruncated ? String(trimmedText.prefix(previewCharCap)) : trimmedText
                    let wrapped = TextLayoutEngine.wrap(excerpt, maxColumns: columns)
                    let wasLineTruncated = wrapped.count > previewLineCap
                    let visibleLines = wasLineTruncated ? Array(wrapped.prefix(previewLineCap)) : wrapped

                    Text(visibleLines.joined(separator: "\n"))
                        .font(.system(size: baseFontSize, design: .monospaced))
                        .lineSpacing(1.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if wasCharTruncated || wasLineTruncated {
                        ruleText()
                        Text(
                            L10n.pick(
                                en: "Excerpt shown · full file prints",
                                de: "Auszug · vollständige Datei wird gedruckt",
                                ru: "Показан фрагмент · печатается весь файл",
                                language: lang
                            )
                        )
                            .font(.system(size: baseFontSize - 1.5, design: .monospaced))
                            .foregroundStyle(secondaryInk)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
        }
    }

    // MARK: - QR & Barcode Preview

    @ViewBuilder
    private func qrLabelPreview(
        headline: String,
        subtitle: String,
        qrPayload: String?,
        barcodePayload: String?,
        barcodeSymbology: BarcodeSymbology,
        footer: String
    ) -> some View {
        let trimmedHeadline = headline.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedQR = qrPayload?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedBarcode = barcodePayload?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedFooter = footer.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 8) {
            if !trimmedHeadline.isEmpty {
                Text(trimmedHeadline.uppercased())
                    .font(.system(size: baseFontSize + 5, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if !trimmedSubtitle.isEmpty {
                Text(trimmedSubtitle)
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if !trimmedHeadline.isEmpty || !trimmedSubtitle.isEmpty {
                ruleText()
            }

            if !trimmedQR.isEmpty {
                qrCodeBlock(payload: trimmedQR, size: paperWidth == .mm80 ? 156 : 128)
            }

            if !trimmedBarcode.isEmpty {
                barcodeBlock(payload: trimmedBarcode, symbology: barcodeSymbology)
            }

            if trimmedQR.isEmpty && trimmedBarcode.isEmpty {
                Text(
                    L10n.pick(
                        en: "Enter a QR or barcode payload\nto generate a preview.",
                        de: "QR- oder Barcode-Inhalt eingeben,\num eine Vorschau zu erzeugen.",
                        ru: "Введите данные QR или штрихкода\nдля предпросмотра.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 20)
            }

            if !trimmedFooter.isEmpty {
                ruleText()
                Text(trimmedFooter)
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Template Preview (All 10 BuiltInTemplateKind Cases)

    @ViewBuilder
    private func templatePreview(document: ReceiptTemplateDocument) -> some View {
        switch document.kind {
        case .dailyTodo:
            dailyTodoPreview(document)
        case .kitchenTicket:
            kitchenTicketPreview(document)
        case .wifiGuestCard:
            wifiGuestCardPreview(document)
        case .blankReceipt:
            blankReceiptPreview(document)
        case .boardingPass:
            boardingPassPreview(document)
        case .pomodoroSprint:
            pomodoroSprintPreview(document)
        case .recipeCard:
            recipeCardPreview(document)
        case .packingList:
            packingListPreview(document)
        case .shippingLabel:
            shippingLabelPreview(document)
        case .habitTracker:
            habitTrackerPreview(document)
        }
    }

    @ViewBuilder
    private func dailyTodoPreview(_ document: ReceiptTemplateDocument) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)

            if document.includeTimestamp {
                timestampLine
            }

            ruleText()

            if document.items.isEmpty {
                Text(
                    L10n.pick(
                        en: "No checklist items yet.",
                        de: "Noch keine Aufgaben.",
                        ru: "Пока нет пунктов.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                ForEach(document.items) { item in
                    HStack(alignment: .top, spacing: 5) {
                        Text(item.isChecked ? "[X]" : "[ ]")
                            .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.label)
                                .font(.system(size: baseFontSize, design: .monospaced))
                                .strikethrough(item.isChecked, color: thermalInk.opacity(0.65))
                            if !item.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(item.value)
                                    .font(.system(size: baseFontSize - 1, design: .monospaced))
                                    .foregroundStyle(secondaryInk)
                            }
                        }
                    }
                }
            }

            templateFooter(document)
        }
    }

    @ViewBuilder
    private func kitchenTicketPreview(_ document: ReceiptTemplateDocument) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: true)

            if document.includeTimestamp {
                timestampLine
            }

            ruleText(character: "=")

            ForEach(document.items) { item in
                let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmedValue.isEmpty {
                    Text(item.label)
                        .font(.system(size: baseFontSize + 0.5, weight: .semibold, design: .monospaced))
                } else {
                    Text(
                        TextLayoutEngine.formatColumns(
                            left: item.label,
                            right: trimmedValue,
                            totalColumns: columns
                        )
                    )
                    .font(.system(size: baseFontSize + 0.2, weight: .medium, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }

            templateFooter(document)
        }
    }

    @ViewBuilder
    private func wifiGuestCardPreview(_ document: ReceiptTemplateDocument) -> some View {
        let trimmedSSID = document.wifiSSID.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPassword = document.wifiPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        let explicitQR = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedWiFiQR: String = {
            if !explicitQR.isEmpty {
                return explicitQR
            }
            guard !trimmedSSID.isEmpty else { return "" }
            return QRAndBarcodeBuilder.wifiPayload(
                ssid: trimmedSSID,
                password: document.wifiPassword,
                security: document.wifiSecurity
            )
        }()

        VStack(spacing: 7) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)

            ruleText(character: "=")

            VStack(alignment: .leading, spacing: 4) {
                if !trimmedSSID.isEmpty {
                    Text(
                        TextLayoutEngine.formatColumns(
                            left: L10n.pick(en: "Network", de: "Netzwerk", ru: "Сеть", language: lang),
                            right: trimmedSSID,
                            totalColumns: columns
                        )
                    )
                    .font(.system(size: baseFontSize, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }

                Text(
                    TextLayoutEngine.formatColumns(
                        left: L10n.pick(en: "Security", de: "Sicherheit", ru: "Защита", language: lang),
                        right: localizedWiFiSecurity(document.wifiSecurity),
                        totalColumns: columns
                    )
                )
                .font(.system(size: baseFontSize, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                if document.wifiSecurity != .none && !trimmedPassword.isEmpty {
                    Text(
                        TextLayoutEngine.formatColumns(
                            left: L10n.pick(en: "Password", de: "Passwort", ru: "Пароль", language: lang),
                            right: trimmedPassword,
                            totalColumns: columns
                        )
                    )
                    .font(.system(size: baseFontSize, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if document.includeQRCode && !resolvedWiFiQR.isEmpty {
                qrCodeBlock(payload: resolvedWiFiQR, size: paperWidth == .mm80 ? 150 : 124)
                    .padding(.top, 2)
                Text(
                    L10n.pick(
                        en: "Scan with Camera to Join",
                        de: "Mit Kamera scannen zum Verbinden",
                        ru: "Наведите камеру для подключения",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize - 1, design: .monospaced))
                    .foregroundStyle(secondaryInk)
            }

            templateFooter(document, suppressesQRCode: true)
        }
    }

    @ViewBuilder
    private func blankReceiptPreview(_ document: ReceiptTemplateDocument) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)

            if document.includeTimestamp {
                timestampLine
            }

            if !document.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                !document.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                document.includeTimestamp {
                ruleText()
            }

            ForEach(document.items) { item in
                let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                if item.isChecked {
                    HStack(alignment: .top, spacing: 4) {
                        Text("[X]")
                            .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                        Text(item.label)
                            .font(.system(size: baseFontSize, design: .monospaced))
                    }
                } else if trimmedValue.isEmpty {
                    Text(item.label)
                        .font(.system(size: baseFontSize, design: .monospaced))
                } else {
                    Text(
                        TextLayoutEngine.formatColumns(
                            left: item.label,
                            right: trimmedValue,
                            totalColumns: columns
                        )
                    )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }

            templateFooter(document)
        }
    }

    @ViewBuilder
    private func boardingPassPreview(_ document: ReceiptTemplateDocument) -> some View {
        let trimmedTitle = document.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = document.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedQR = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 7) {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "airplane")
                        .font(.system(size: baseFontSize + 3, weight: .bold))
                    Text(
                        (
                            trimmedTitle.isEmpty
                                ? L10n.pick(en: "BOARDING PASS", de: "BOARDKARTE", ru: "ПОСАДОЧНЫЙ ТАЛОН", language: lang)
                                : trimmedTitle
                        ).uppercased()
                    )
                        .font(.system(size: baseFontSize + 3.5, weight: .black, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(paperLightInk)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .background(thermalInk)

                if !trimmedSubtitle.isEmpty {
                    Text(trimmedSubtitle.uppercased())
                        .font(.system(size: baseFontSize + 1.5, weight: .bold, design: .monospaced))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }

                if document.includeTimestamp {
                    timestampLine
                }
            }

            ruleText(character: "=")

            VStack(alignment: .leading, spacing: 5) {
                ForEach(document.items) { item in
                    let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmedValue.isEmpty {
                        Text(item.label.uppercased())
                            .font(.system(size: baseFontSize, weight: .bold, design: .monospaced))
                    } else {
                        Text(
                            TextLayoutEngine.formatColumns(
                                left: item.label.uppercased(),
                                right: trimmedValue,
                                totalColumns: columns
                            )
                        )
                        .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    }
                }
            }

            if document.includeQRCode && !trimmedQR.isEmpty {
                ruleText(character: "-")
                    .padding(.top, 2)

                if isShortPrintableASCII(trimmedQR, maxLength: 24) {
                    barcodeBlock(payload: trimmedQR, symbology: .code128)
                } else {
                    qrCodeBlock(payload: trimmedQR, size: paperWidth == .mm80 ? 120 : 100)
                }
            }

            templateFooter(document, suppressesQRCode: true)
        }
    }

    @ViewBuilder
    private func pomodoroSprintPreview(_ document: ReceiptTemplateDocument) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "timer")
                    .font(.system(size: baseFontSize + 2, weight: .bold))
                Text(
                    (
                        document.title.isEmpty
                            ? L10n.pick(en: "POMODORO SPRINT", de: "POMODORO-SPRINT", ru: "ПОМОДОРО-СПРИНТ", language: lang)
                            : document.title
                    ).uppercased()
                )
                    .font(.system(size: baseFontSize + 3, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .frame(maxWidth: .infinity)

            if !document.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(document.subtitle)
                    .font(.system(size: baseFontSize - 0.3, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if document.includeTimestamp {
                timestampLine
            }

            ruleText(character: "=")

            if document.items.isEmpty {
                Text(
                    L10n.pick(
                        en: "No sprint blocks configured.",
                        de: "Keine Sprint-Blöcke vorhanden.",
                        ru: "Блоки спринта не добавлены.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(document.items.enumerated()), id: \.element.id) { index, item in
                    let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    HStack(alignment: .top, spacing: 5) {
                        Text(item.isChecked ? "[X]" : "[ ]")
                            .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                        Text(item.label)
                            .font(.system(size: baseFontSize, weight: .medium, design: .monospaced))
                            .strikethrough(item.isChecked, color: thermalInk.opacity(0.65))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !trimmedValue.isEmpty {
                            Text(trimmedValue)
                                .font(.system(size: baseFontSize - 0.3, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .overlay {
                                    Rectangle()
                                        .strokeBorder(thermalInk.opacity(0.6), lineWidth: 0.8)
                                }
                        }
                    }

                    if index < document.items.count - 1 {
                        Rectangle()
                            .fill(thermalInk.opacity(0.14))
                            .frame(height: 0.6)
                    }
                }
            }

            templateFooter(document)
        }
    }

    @ViewBuilder
    private func recipeCardPreview(_ document: ReceiptTemplateDocument) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ruleText(character: "=")
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)
            if document.includeTimestamp {
                timestampLine
            }
            ruleText(character: "=")

            if document.items.isEmpty {
                Text(
                    L10n.pick(
                        en: "Add ingredients or steps.",
                        de: "Zutaten oder Schritte hinzufügen.",
                        ru: "Добавьте ингредиенты или шаги.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                ForEach(document.items) { item in
                    let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if item.isChecked {
                        HStack(alignment: .top, spacing: 5) {
                            Text("[X]")
                                .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                            Text(item.label)
                                .font(.system(size: baseFontSize, design: .monospaced))
                                .strikethrough(true, color: thermalInk.opacity(0.65))
                        }
                    } else if !trimmedValue.isEmpty {
                        Text(
                            TextLayoutEngine.formatColumns(
                                left: item.label,
                                right: trimmedValue,
                                totalColumns: columns,
                                fillChar: "."
                            )
                        )
                        .font(.system(size: baseFontSize, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    } else {
                        Text(item.label)
                            .font(.system(size: baseFontSize, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            templateFooter(document)
        }
    }

    @ViewBuilder
    private func packingListPreview(_ document: ReceiptTemplateDocument) -> some View {
        let checkedCount = document.items.filter(\.isChecked).count

        VStack(alignment: .leading, spacing: 6) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)

            if document.includeTimestamp {
                timestampLine
            }

            ruleText(character: "=")

            if document.items.isEmpty {
                Text(
                    L10n.pick(
                        en: "No packing items yet.",
                        de: "Noch keine Packliste.",
                        ru: "Список вещей пуст.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                ForEach(document.items) { item in
                    let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    HStack(alignment: .top, spacing: 5) {
                        Text(item.isChecked ? "[X]" : "[ ]")
                            .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                        Text(item.label)
                            .font(.system(size: baseFontSize, design: .monospaced))
                            .strikethrough(item.isChecked, color: thermalInk.opacity(0.65))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !trimmedValue.isEmpty {
                            Text(trimmedValue)
                                .font(.system(size: baseFontSize - 0.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(secondaryInk)
                        }
                    }
                }

                ruleText()
                Text(
                    TextLayoutEngine.formatColumns(
                        left: L10n.pick(en: "PACKED", de: "GEPACKT", ru: "СОБРАНО", language: lang),
                        right: "\(checkedCount)/\(document.items.count)",
                        totalColumns: columns
                    )
                )
                .font(.system(size: baseFontSize - 0.3, weight: .bold, design: .monospaced))
                .lineLimit(1)
            }

            templateFooter(document)
        }
    }

    @ViewBuilder
    private func shippingLabelPreview(_ document: ReceiptTemplateDocument) -> some View {
        let trimmedTitle = document.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = document.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedQR = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFooter = document.footerNote.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 2) {
                Text(
                    (
                        trimmedTitle.isEmpty
                            ? L10n.pick(en: "SHIPPING LABEL", de: "VERSANDETIKETT", ru: "ПОЧТОВАЯ ЭТИКЕТКА", language: lang)
                            : trimmedTitle
                    ).uppercased()
                )
                    .font(.system(size: baseFontSize + 4, weight: .black, design: .monospaced))
                    .foregroundStyle(paperLightInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                if !trimmedSubtitle.isEmpty {
                    Text(trimmedSubtitle.uppercased())
                        .font(.system(size: baseFontSize - 0.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(paperLightInk.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 6)
            .background(thermalInk)

            Rectangle()
                .fill(thermalInk)
                .frame(height: 2)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(document.items.enumerated()), id: \.element.id) { index, item in
                    let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    VStack(alignment: .leading, spacing: 1) {
                        if trimmedValue.isEmpty {
                            Text(item.label)
                                .font(.system(size: baseFontSize + 0.6, weight: .bold, design: .monospaced))
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text(item.label.uppercased())
                                .font(.system(size: baseFontSize - 1.6, weight: .bold, design: .monospaced))
                                .foregroundStyle(secondaryInk)
                            Text(trimmedValue)
                                .font(.system(size: baseFontSize + 0.6, weight: .bold, design: .monospaced))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if index < document.items.count - 1 {
                        Rectangle()
                            .fill(thermalInk.opacity(0.35))
                            .frame(height: 0.8)
                    }
                }
            }
            .padding(8)

            if document.includeQRCode && !trimmedQR.isEmpty {
                Rectangle()
                    .fill(thermalInk)
                    .frame(height: 2)

                Group {
                    if isShortPrintableASCII(trimmedQR, maxLength: 24) {
                        barcodeBlock(payload: trimmedQR, symbology: .code128)
                    } else {
                        qrCodeBlock(payload: trimmedQR, size: paperWidth == .mm80 ? 116 : 96)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
            }

            if !trimmedFooter.isEmpty {
                Rectangle()
                    .fill(thermalInk.opacity(0.6))
                    .frame(height: 1)
                Text(trimmedFooter)
                    .font(.system(size: baseFontSize - 0.8, weight: .medium, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 6)
            }
        }
        .overlay {
            Rectangle()
                .strokeBorder(thermalInk, lineWidth: 2.5)
        }
    }

    @ViewBuilder
    private func habitTrackerPreview(_ document: ReceiptTemplateDocument) -> some View {
        let dayLabels: [String] = {
            switch lang {
            case .english: return ["M", "T", "W", "T", "F", "S", "S"]
            case .german: return ["M", "D", "M", "D", "F", "S", "S"]
            case .russian: return ["П", "В", "С", "Ч", "П", "С", "В"]
            }
        }()
        let boxSize: CGFloat = paperWidth == .mm80 ? 12 : 9.5
        let boxSpacing: CGFloat = paperWidth == .mm80 ? 4 : 2.5

        VStack(alignment: .leading, spacing: 6) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)

            if document.includeTimestamp {
                timestampLine
            }

            ruleText(character: "=")

            if document.items.isEmpty {
                Text(
                    L10n.pick(
                        en: "No habits added yet.",
                        de: "Noch keine Gewohnheiten.",
                        ru: "Привычки пока не добавлены.",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                HStack(spacing: 4) {
                    Text(L10n.pick(en: "HABIT", de: "GEWOHNHEIT", ru: "ПРИВЫЧКА", language: lang))
                        .font(.system(size: baseFontSize - 1, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: boxSpacing) {
                        ForEach(Array(dayLabels.enumerated()), id: \.offset) { _, day in
                            Text(day)
                                .font(.system(size: baseFontSize - 1.2, weight: .bold, design: .monospaced))
                                .frame(width: boxSize)
                        }
                    }
                }

                ruleText()

                ForEach(document.items) { item in
                    let trimmedValue = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .center, spacing: 4) {
                            Text(item.label)
                                .font(.system(size: baseFontSize - 0.2, design: .monospaced))
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            HStack(spacing: boxSpacing) {
                                ForEach(0..<7, id: \.self) { dayIndex in
                                    let marked = item.isChecked && dayIndex == 0
                                    ZStack {
                                        Rectangle()
                                            .strokeBorder(thermalInk, lineWidth: 1)
                                            .frame(width: boxSize, height: boxSize)
                                        if marked {
                                            Rectangle()
                                                .fill(thermalInk)
                                                .frame(width: boxSize - 4, height: boxSize - 4)
                                        }
                                    }
                                }
                            }
                        }

                        if !trimmedValue.isEmpty {
                            Text(trimmedValue)
                                .font(.system(size: baseFontSize - 1.4, design: .monospaced))
                                .foregroundStyle(secondaryInk)
                        }
                    }
                    .padding(.vertical, 1)
                }
            }

            templateFooter(document)
        }
    }

    // MARK: - Thermal Label Preview

    @ViewBuilder
    private func labelPreview(_ document: ThermalLabelDocument) -> some View {
        let lines = ThermalLabelEngine.previewLines(
            for: document,
            paperWidth: paperWidth,
            language: lang
        )
        let lineFontSize = fittedMonospacedFontSize(for: lines, maxSize: baseFontSize, minSize: 6.2)

        VStack(alignment: .leading, spacing: 2.5) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, rawLine in
                let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty {
                    Spacer()
                        .frame(height: 4)
                } else if isRepeatedRule(trimmed, character: "=") {
                    ruleText(character: "=")
                } else if isRepeatedRule(trimmed, character: "-") {
                    ruleText(character: "-")
                } else if rawLine.contains("8<") {
                    scissorDividerView(label: cleanedScissorLabel(from: rawLine))
                        .padding(.vertical, 3)
                } else if trimmed.hasPrefix("[QR"), trimmed.hasSuffix("]") {
                    labelQRPlaceholder(tag: trimmed)
                        .padding(.vertical, 4)
                } else {
                    let isHeader = isLabelHeaderLine(at: index, in: lines, trimmed: trimmed)
                    let isWarning = trimmed.hasPrefix("!") || trimmed.hasPrefix("***")
                    Text(rawLine)
                        .font(.system(
                            size: isHeader ? min(baseFontSize + 1.4, lineFontSize + 1.4) : lineFontSize,
                            weight: (isHeader || isWarning) ? .bold : .regular,
                            design: .monospaced
                        ))
                        .foregroundStyle(isWarning ? thermalInk : (isHeader ? thermalInk : thermalInk.opacity(0.95)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityLabel(
            L10n.pick(
                en: "\(document.kind.displayName(for: lang)) thermal label preview",
                de: "\(document.kind.displayName(for: lang))-Etikett-Vorschau",
                ru: "Предпросмотр этикетки: \(document.kind.displayName(for: lang))",
                language: lang
            )
        )
    }

    @ViewBuilder
    private func labelQRPlaceholder(tag: String) -> some View {
        let size: CGFloat = paperWidth == .mm80 ? 78 : 66
        VStack(spacing: 3) {
            ZStack {
                Rectangle()
                    .strokeBorder(thermalInk, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    .frame(width: size, height: size)
                Image(systemName: "qrcode")
                    .font(.system(size: size * 0.56, weight: .regular))
                    .foregroundStyle(thermalInk)
            }
            Text(tag.trimmingCharacters(in: CharacterSet(charactersIn: "[]")))
                .font(.system(size: baseFontSize - 1.6, weight: .medium, design: .monospaced))
                .foregroundStyle(secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Trivia Card Preview

    @ViewBuilder
    private func triviaPreview(_ card: TriviaCard, includeAnswerFold: Bool) -> some View {
        let title = L10n.pick(en: "TRIVIA CARD", de: "QUIZKARTE", ru: "ВИКТОРИНА", language: lang)
        let category = card.category.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: baseFontSize + 4.5, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

            if !category.isEmpty {
                Text(category.uppercased(with: Locale(identifier: lang.localeIdentifier)))
                    .font(.system(size: baseFontSize - 0.8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            ruleText(character: "=")

            Text(card.question.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: baseFontSize + 0.4, weight: .bold, design: .monospaced))
                .lineSpacing(1.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(card.options.enumerated()), id: \.offset) { index, option in
                    let letter = triviaOptionLetter(for: index)
                    HStack(alignment: .top, spacing: 5) {
                        Text("[ ] \(letter))")
                            .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                        Text(option)
                            .font(.system(size: baseFontSize, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 2)

            if includeAnswerFold, card.options.indices.contains(card.correctIndex) {
                let foldLabel = L10n.pick(en: "FOLD HERE", de: "HIER FALTEN", ru: "СОГНУТЬ ЗДЕСЬ", language: lang)
                let answerPrefix = L10n.pick(en: "ANSWER", de: "ANTWORT", ru: "ОТВЕТ", language: lang)
                let letter = triviaOptionLetter(for: card.correctIndex)

                scissorDividerView(label: foldLabel, symbolName: "arrow.down.to.line")
                    .padding(.top, 8)
                    .padding(.bottom, 2)

                Text("\(answerPrefix): \(letter)) \(card.options[card.correctIndex])")
                    .font(.system(size: baseFontSize, weight: .bold, design: .monospaced))
                    .foregroundStyle(paperLightInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 6)
                    .background(thermalInk)
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Fold-to-reveal answer: \(letter), \(card.options[card.correctIndex])",
                            de: "Falt-Antwort: \(letter), \(card.options[card.correctIndex])",
                            ru: "Ответ при сгибе: \(letter), \(card.options[card.correctIndex])",
                            language: lang
                        )
                    )
            }

            Text("#\(card.seed % 100_000)")
                .font(.system(size: baseFontSize - 1.6, design: .monospaced))
                .foregroundStyle(secondaryInk)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
        }
    }

    // MARK: - Would You Rather Preview

    @ViewBuilder
    private func wouldYouRatherPreview(_ prompt: ConversationPrompt) -> some View {
        let title = L10n.pick(
            en: "WOULD YOU RATHER?",
            de: "ENTWEDER / ODER?",
            ru: "ЧТО ВЫБЕРЕШЬ?",
            language: lang
        )
        let category = prompt.category.trimmingCharacters(in: .whitespacesAndNewlines)
        let orText = L10n.pick(en: "-- OR --", de: "-- ODER --", ru: "-- ИЛИ --", language: lang)
        let tallyHeader = L10n.pick(en: "VOTE TALLY", de: "ABSTIMMUNG", ru: "ГОЛОСОВАНИЕ", language: lang)
        let whyLabel = L10n.pick(en: "Why?", de: "Warum?", ru: "Почему?", language: lang)

        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: baseFontSize + 4, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

            if !category.isEmpty {
                Text(category.uppercased(with: Locale(identifier: lang.localeIdentifier)))
                    .font(.system(size: baseFontSize - 0.8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            ruleText(character: "=")

            HStack(alignment: .top, spacing: 5) {
                Text("[ ] A)")
                    .font(.system(size: baseFontSize + 0.2, weight: .bold, design: .monospaced))
                Text(prompt.optionA.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: baseFontSize + 0.2, weight: .bold, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(orText)
                .font(.system(size: baseFontSize - 0.6, weight: .semibold, design: .monospaced))
                .foregroundStyle(secondaryInk)
                .frame(maxWidth: .infinity, alignment: .center)

            HStack(alignment: .top, spacing: 5) {
                Text("[ ] B)")
                    .font(.system(size: baseFontSize + 0.2, weight: .bold, design: .monospaced))
                Text(prompt.optionB.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: baseFontSize + 0.2, weight: .bold, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 5) {
                Text(tallyHeader)
                    .font(.system(size: baseFontSize - 1.2, weight: .bold, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .center)

                HStack(spacing: 8) {
                    VStack(spacing: 3) {
                        Text("A")
                            .font(.system(size: baseFontSize, weight: .black, design: .monospaced))
                        Rectangle()
                            .fill(thermalInk.opacity(0.6))
                            .frame(height: 1)
                            .padding(.top, 12)
                    }
                    .frame(maxWidth: .infinity)

                    Rectangle()
                        .fill(thermalInk.opacity(0.45))
                        .frame(width: 1, height: 32)

                    VStack(spacing: 3) {
                        Text("B")
                            .font(.system(size: baseFontSize, weight: .black, design: .monospaced))
                        Rectangle()
                            .fill(thermalInk.opacity(0.6))
                            .frame(height: 1)
                            .padding(.top, 12)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(8)
            .overlay {
                Rectangle()
                    .strokeBorder(thermalInk, lineWidth: 1.2)
            }
            .padding(.top, 2)

            HStack(spacing: 6) {
                Text(whyLabel)
                    .font(.system(size: baseFontSize - 0.5, weight: .semibold, design: .monospaced))
                Rectangle()
                    .fill(thermalInk.opacity(0.5))
                    .frame(height: 0.8)
                    .padding(.top, 6)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Shared Fragments

    private enum PuzzlePreviewSection {
        case lines([String])
        case scissorDivider(String)
    }

    private func splitOnScissorLines(_ lines: [String]) -> [PuzzlePreviewSection] {
        var result: [PuzzlePreviewSection] = []
        var buffer: [String] = []

        for line in lines {
            if line.contains("8<") {
                if !buffer.isEmpty {
                    result.append(.lines(buffer))
                    buffer.removeAll(keepingCapacity: true)
                }
                result.append(.scissorDivider(line))
            } else {
                buffer.append(line)
            }
        }
        if !buffer.isEmpty {
            result.append(.lines(buffer))
        }
        return result
    }

    private func cleanedScissorLabel(from rawLine: String) -> String {
        let stripped = rawLine
            .replacingOccurrences(of: "8<", with: "")
            .replacingOccurrences(of: "- ", with: "")
            .replacingOccurrences(of: " -", with: "")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "-")))
        return stripped
    }

    private func scissorDividerView(label: String, symbolName: String = "scissors") -> some View {
        HStack(spacing: 4) {
            HorizontalDashedLine()
                .stroke(thermalInk.opacity(0.55), style: StrokeStyle(lineWidth: 0.9, dash: [4, 3]))
                .frame(height: 1)

            HStack(spacing: 3) {
                Image(systemName: symbolName)
                    .font(.system(size: max(8, baseFontSize - 1), weight: .semibold))
                if !label.isEmpty {
                    Text(label.uppercased())
                        .font(.system(size: max(6.8, baseFontSize - 2), weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(secondaryInk)
            .fixedSize(horizontal: true, vertical: false)

            HorizontalDashedLine()
                .stroke(thermalInk.opacity(0.55), style: StrokeStyle(lineWidth: 0.9, dash: [4, 3]))
                .frame(height: 1)
        }
        .accessibilityHidden(true)
    }

    private func isRepeatedRule(_ trimmed: String, character: Character) -> Bool {
        trimmed.count >= 6 && trimmed.allSatisfy { $0 == character }
    }

    private func isLabelHeaderLine(at index: Int, in lines: [String], trimmed: String) -> Bool {
        if index > 0 {
            let prev = lines[index - 1].trimmingCharacters(in: .whitespaces)
            if isRepeatedRule(prev, character: "=") {
                return true
            }
        }
        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
            return true
        }
        return false
    }

    private func triviaOptionLetter(for index: Int) -> String {
        let letters = ["A", "B", "C", "D", "E", "F"]
        if letters.indices.contains(index) {
            return letters[index]
        }
        return "\(index + 1)"
    }

    private var timestampLine: some View {
        Text(TimestampFormatterCache.shared.format(Date(), for: lang))
            .font(.system(size: baseFontSize - 0.5, design: .monospaced))
            .foregroundStyle(secondaryInk)
            .frame(maxWidth: .infinity)
    }

    private func localizedWiFiSecurity(_ security: WiFiSecurityType) -> String {
        switch security {
        case .wpa, .wep:
            return security.displayName
        case .none:
            return L10n.pick(
                en: "Open (No Password)",
                de: "Offen (ohne Passwort)",
                ru: "Открытая (без пароля)",
                language: lang
            )
        }
    }

    @ViewBuilder
    private func dashedPlaceholder(systemImage: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(secondaryInk)
            Text(title)
                .font(.system(size: baseFontSize + 0.5, weight: .bold, design: .monospaced))
            Text(subtitle)
                .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                .foregroundStyle(secondaryInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .overlay {
            Rectangle()
                .strokeBorder(
                    thermalInk.opacity(0.45),
                    style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
        }
    }

    @ViewBuilder
    private func templateHeader(title: String, subtitle: String, inverted: Bool) -> some View {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 3) {
            if !trimmedTitle.isEmpty {
                if inverted {
                    Text(trimmedTitle.uppercased())
                        .font(.system(size: baseFontSize + 4.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(paperLightInk)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 6)
                        .background(thermalInk)
                } else {
                    Text(trimmedTitle.uppercased())
                        .font(.system(size: baseFontSize + 4.5, weight: .bold, design: .monospaced))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }

            if !trimmedSubtitle.isEmpty {
                Text(trimmedSubtitle)
                    .font(.system(size: baseFontSize - 0.3, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func templateFooter(_ document: ReceiptTemplateDocument, suppressesQRCode: Bool = false) -> some View {
        let trimmedQR = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFooter = document.footerNote.trimmingCharacters(in: .whitespacesAndNewlines)

        if !suppressesQRCode && document.includeQRCode && !trimmedQR.isEmpty {
            ruleText()
                .padding(.top, 2)
            qrCodeBlock(payload: trimmedQR, size: paperWidth == .mm80 ? 124 : 104)
                .frame(maxWidth: .infinity)
        }

        if !trimmedFooter.isEmpty {
            ruleText()
                .padding(.top, 2)
            Text(trimmedFooter)
                .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                .foregroundStyle(secondaryInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func qrCodeBlock(payload: String, size: CGFloat) -> some View {
        if let image = ThermalCodeGenerator.makeQRCode(from: payload) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .blendMode(.multiply)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(
                    L10n.pick(
                        en: "QR code for \(payload)",
                        de: "QR-Code für \(payload)",
                        ru: "QR-код для \(payload)",
                        language: lang
                    )
                )
        }
    }

    @ViewBuilder
    private func barcodeBlock(payload: String, symbology: BarcodeSymbology) -> some View {
        VStack(spacing: 4) {
            if let image = ThermalCodeGenerator.makeCode128Barcode(from: payload) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: printableWidth - 8, maxHeight: 72)
                    .blendMode(.multiply)
                    .accessibilityLabel(
                        L10n.pick(
                            en: "\(symbology.displayName) barcode for \(payload)",
                            de: "\(symbology.displayName)-Barcode für \(payload)",
                            ru: "Штрихкод \(symbology.displayName): \(payload)",
                            language: lang
                        )
                    )
            } else {
                Text(
                    L10n.pick(
                        en: "Invalid barcode characters",
                        de: "Ungültige Barcode-Zeichen",
                        ru: "Недопустимые символы штрихкода",
                        language: lang
                    )
                )
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .padding(.vertical, 12)
            }

            Text(payload)
                .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(
                symbology == .code128
                    ? symbology.displayName
                    : L10n.pick(
                        en: "\(symbology.displayName) · visual preview",
                        de: "\(symbology.displayName) · Vorschau",
                        ru: "\(symbology.displayName) · предпросмотр",
                        language: lang
                    )
            )
                .font(.system(size: baseFontSize - 2, design: .monospaced))
                .foregroundStyle(secondaryInk)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
    }

    private func ruleText(character: Character = "-") -> some View {
        Text(TextLayoutEngine.horizontalRule(columns: columns, character: character))
            .font(.system(size: baseFontSize, design: .monospaced))
            .foregroundStyle(thermalInk.opacity(0.65))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
    }

    private func fittedMonospacedFontSize(for lines: [String], maxSize: CGFloat, minSize: CGFloat) -> CGFloat {
        let maxChars = max(1, lines.map(\.count).max() ?? columns)
        return min(maxSize, max(minSize, printableWidth / (CGFloat(maxChars) * 0.615)))
    }

    private func repeatingPattern(_ unit: String, targetLength: Int) -> String {
        guard !unit.isEmpty, targetLength > 0 else { return "" }
        let repeats = max(1, (targetLength + unit.count - 1) / unit.count)
        return String(String(repeating: unit, count: repeats).prefix(targetLength))
            .trimmingCharacters(in: .whitespaces)
    }

    private func isShortPrintableASCII(_ value: String, maxLength: Int) -> Bool {
        !value.isEmpty
            && value.count <= maxLength
            && value.utf8.allSatisfy { $0 >= 0x20 && $0 <= 0x7E }
    }
}

private final class TimestampFormatterCache: @unchecked Sendable {
    static let shared = TimestampFormatterCache()

    private let lock = NSLock()
    private var formatters: [AppLanguage: DateFormatter] = [:]

    func format(_ date: Date, for language: AppLanguage) -> String {
        lock.lock()
        defer { lock.unlock() }

        let formatter: DateFormatter
        if let cached = formatters[language] {
            formatter = cached
        } else {
            let created = DateFormatter()
            created.calendar = Calendar(identifier: .gregorian)
            created.timeZone = .autoupdatingCurrent
            switch language {
            case .english:
                created.locale = Locale(identifier: "en_US_POSIX")
                created.dateFormat = "yyyy-MM-dd HH:mm"
            case .german:
                created.locale = Locale(identifier: "de_DE")
                created.dateFormat = "dd.MM.yyyy HH:mm"
            case .russian:
                created.locale = Locale(identifier: "ru_RU")
                created.dateFormat = "dd.MM.yyyy HH:mm"
            }
            formatters[language] = created
            formatter = created
        }
        return formatter.string(from: date)
    }
}

private struct HorizontalDashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

private struct TearOffPaperShape: Shape {
    let toothWidth: CGFloat
    let toothHeight: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        guard width > 0, height > toothHeight * 2 else {
            return Path(rect)
        }

        let toothCount = max(4, Int((width / toothWidth).rounded()))
        let actualToothWidth = width / CGFloat(toothCount)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + toothHeight))
        for index in 0..<toothCount {
            let startX = rect.minX + CGFloat(index) * actualToothWidth
            let peakX = startX + actualToothWidth * 0.5
            let endX = startX + actualToothWidth
            path.addLine(to: CGPoint(x: peakX, y: rect.minY))
            path.addLine(to: CGPoint(x: endX, y: rect.minY + toothHeight))
        }

        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - toothHeight))

        for index in stride(from: toothCount - 1, through: 0, by: -1) {
            let startX = rect.minX + CGFloat(index) * actualToothWidth
            let peakX = startX + actualToothWidth * 0.5
            path.addLine(to: CGPoint(x: peakX, y: rect.maxY))
            path.addLine(to: CGPoint(x: startX, y: rect.maxY - toothHeight))
        }

        path.closeSubpath()
        return path
    }
}

private struct CheckeredBandShape: Shape {
    let squareSize: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard squareSize > 0, rect.width > 0, rect.height > 0 else {
            return path
        }
        let cols = Int(ceil(rect.width / squareSize))
        let rows = max(1, Int(ceil(rect.height / squareSize)))
        for row in 0..<rows {
            let y = rect.minY + CGFloat(row) * squareSize
            let h = min(squareSize, rect.maxY - y)
            for col in 0..<cols where (row + col).isMultiple(of: 2) {
                let x = rect.minX + CGFloat(col) * squareSize
                let w = min(squareSize, rect.maxX - x)
                path.addRect(CGRect(x: x, y: y, width: w, height: h))
            }
        }
        return path
    }
}

@MainActor
private enum ThermalCodeGenerator {
    private static let context = CIContext()

    private static let qrCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        return cache
    }()

    private static let barcodeCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        return cache
    }()

    static func makeQRCode(from payload: String) -> UIImage? {
        guard !payload.isEmpty else { return nil }
        let key = payload as NSString
        if let cached = qrCache.object(forKey: key) {
            return cached
        }
        guard let data = payload.data(using: .utf8) else {
            return nil
        }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        qrCache.setObject(image, forKey: key)
        return image
    }

    static func makeCode128Barcode(from payload: String) -> UIImage? {
        guard !payload.isEmpty else { return nil }
        let key = payload as NSString
        if let cached = barcodeCache.object(forKey: key) {
            return cached
        }
        guard let asciiData = payload.data(using: .ascii) else {
            return nil
        }

        let filter = CIFilter.code128BarcodeGenerator()
        filter.message = asciiData
        filter.quietSpace = 4

        guard let outputImage = filter.outputImage, !outputImage.extent.isEmpty else {
            return nil
        }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 3, y: 3))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        barcodeCache.setObject(image, forKey: key)
        return image
    }
}
