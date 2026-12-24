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
}

public struct ThermalPaperPreview: View {
    @Environment(\.colorScheme) private var colorScheme

    private let paperWidth: PaperWidth
    private let content: ThermalPreviewContent

    public init(paperWidth: PaperWidth, content: ThermalPreviewContent) {
        self.paperWidth = paperWidth
        self.content = content
    }

    private var idealPaperWidth: CGFloat {
        paperWidth == .mm80 ? 332 : 242
    }

    private var horizontalPadding: CGFloat {
        paperWidth == .mm80 ? 18 : 13
    }

    private var columns: Int {
        paperWidth.charactersPerLineFontA
    }

    private var baseFontSize: CGFloat {
        let printableWidth = idealPaperWidth - (horizontalPadding * 2)
        return max(8.6, min(10.6, printableWidth / (CGFloat(columns) * 0.605)))
    }

    private var thermalInk: Color {
        Color(red: 0.11, green: 0.12, blue: 0.14)
    }

    private var secondaryInk: Color {
        Color(red: 0.28, green: 0.30, blue: 0.33)
    }

    private let toothHeight: CGFloat = 5.5

    public var body: some View {
        VStack(spacing: 10) {
            paperSheet
                .frame(maxWidth: idealPaperWidth)

            Text("\(paperWidth.millimeterWidth)mm · \(paperWidth.dotWidth) dots · \(columns) cols")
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
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.48 : 0.16),
            radius: colorScheme == .dark ? 26 : 20,
            x: 0,
            y: 12
        )
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.25 : 0.07),
            radius: 4,
            x: 0,
            y: 2
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Thermal receipt preview, \(paperWidth.millimeterWidth) millimeter paper")
    }

    private var paperGrainOverlay: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            var seed: UInt64 = 0x51A7_9E3D_42C1_B8F5
            let count = Int(min(420, (size.width * size.height) / 220))
            for _ in 0..<count {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = CGFloat((seed >> 33) % UInt64(max(1, Int(size.width))))
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let y = CGFloat((seed >> 33) % UInt64(max(1, Int(size.height))))
                let isDark = (seed & 1) == 0
                let rect = CGRect(x: x, y: y, width: 1.0, height: 1.0)
                context.fill(
                    Path(rect),
                    with: .color(isDark ? .black.opacity(0.025) : .white.opacity(0.35))
                )
            }
        }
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
                Text(formattedTimestamp())
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 2)
            }

            if !trimmedTitle.isEmpty || includeTimestamp {
                ruleText()
                    .padding(.vertical, 2)
            }

            if blocks.isEmpty {
                Text("Type a note to see a live thermal preview.")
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
                    .accessibilityLabel("Dithered thermal image preview")
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.title2)
                        .foregroundStyle(secondaryInk)
                    Text("SELECT A PHOTO")
                        .font(.system(size: baseFontSize + 0.5, weight: .bold, design: .monospaced))
                    Text("1-bit dithered preview\nrenders here at \(paperWidth.dotWidth) dots.")
                        .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                        .foregroundStyle(secondaryInk)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 34)
                .overlay {
                    Rectangle()
                        .strokeBorder(
                            thermalInk.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                }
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
                Text("Enter a QR or barcode payload\nto generate a preview.")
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

    // MARK: - Template Preview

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
        }
    }

    @ViewBuilder
    private func dailyTodoPreview(_ document: ReceiptTemplateDocument) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)

            if document.includeTimestamp {
                Text(formattedTimestamp())
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
            }

            ruleText()

            if document.items.isEmpty {
                Text("No checklist items yet.")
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
                Text(formattedTimestamp())
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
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
                            left: "Network",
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
                        left: "Security",
                        right: document.wifiSecurity.displayName,
                        totalColumns: columns
                    )
                )
                .font(.system(size: baseFontSize, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                if document.wifiSecurity != .none && !trimmedPassword.isEmpty {
                    Text(
                        TextLayoutEngine.formatColumns(
                            left: "Password",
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
                Text("Scan with Camera to Join")
                    .font(.system(size: baseFontSize - 1, design: .monospaced))
                    .foregroundStyle(secondaryInk)
            }

            templateFooter(document)
        }
    }

    @ViewBuilder
    private func blankReceiptPreview(_ document: ReceiptTemplateDocument) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            templateHeader(title: document.title, subtitle: document.subtitle, inverted: false)

            if document.includeTimestamp {
                Text(formattedTimestamp())
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .frame(maxWidth: .infinity)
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

    // MARK: - Shared Template Fragments

    @ViewBuilder
    private func templateHeader(title: String, subtitle: String, inverted: Bool) -> some View {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 3) {
            if !trimmedTitle.isEmpty {
                if inverted {
                    Text(trimmedTitle.uppercased())
                        .font(.system(size: baseFontSize + 4.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.99, green: 0.985, blue: 0.97))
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
    private func templateFooter(_ document: ReceiptTemplateDocument) -> some View {
        let trimmedQR = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFooter = document.footerNote.trimmingCharacters(in: .whitespacesAndNewlines)

        if document.kind != .wifiGuestCard && document.includeQRCode && !trimmedQR.isEmpty {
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
                .accessibilityLabel("QR code for \(payload)")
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
                    .frame(maxWidth: idealPaperWidth - (horizontalPadding * 2) - 8, maxHeight: 72)
                    .blendMode(.multiply)
                    .accessibilityLabel("\(symbology.displayName) barcode for \(payload)")
            } else {
                Text("Invalid barcode characters")
                    .font(.system(size: baseFontSize - 0.5, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .padding(.vertical, 12)
            }

            Text(payload)
                .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(symbology == .code128 ? symbology.displayName : "\(symbology.displayName) · visual preview")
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

    private func formattedTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: Date())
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

@MainActor
private enum ThermalCodeGenerator {
    private static let context = CIContext()

    static func makeQRCode(from payload: String) -> UIImage? {
        guard !payload.isEmpty, let data = payload.data(using: .utf8) else {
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
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }

    static func makeCode128Barcode(from payload: String) -> UIImage? {
        guard !payload.isEmpty,
              let asciiData = payload.data(using: .ascii)
        else {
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
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }
}
