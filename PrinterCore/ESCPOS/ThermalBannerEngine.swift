import Foundation

/// Orientation mode for thermal banner printing.
public enum BannerOrientation: String, CaseIterable, Identifiable, Codable, Sendable {
    case sideways
    case stacked

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sideways: return "Sideways"
        case .stacked: return "Stacked"
        }
    }

    public func displayName(for language: AppLanguage) -> String {
        switch language {
        case .english:
            return displayName
        case .german:
            switch self {
            case .sideways: return "Quer"
            case .stacked: return "Gestapelt"
            }
        case .russian:
            switch self {
            case .sideways: return "Вдоль ленты"
            case .stacked: return "Столбцом"
            }
        }
    }
}

/// Decorative border pattern rendered on thermal banners.
public enum BannerDecoration: String, CaseIterable, Identifiable, Codable, Sendable {
    case clean
    case stars
    case stripes
    case checkered
    case arrows

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .clean: return "Clean"
        case .stars: return "Stars"
        case .stripes: return "Stripes"
        case .checkered: return "Checkered"
        case .arrows: return "Arrows"
        }
    }

    public func displayName(for language: AppLanguage) -> String {
        switch language {
        case .english:
            return displayName
        case .german:
            switch self {
            case .clean: return "Schlicht"
            case .stars: return "Sterne"
            case .stripes: return "Streifen"
            case .checkered: return "Kariert"
            case .arrows: return "Pfeile"
            }
        case .russian:
            switch self {
            case .clean: return "Чистый"
            case .stars: return "Звёзды"
            case .stripes: return "Полосы"
            case .checkered: return "Шахматы"
            case .arrows: return "Стрелки"
            }
        }
    }
}

/// Configuration for a printable sideways or stacked thermal banner.
public struct BannerDocument: Equatable, Codable, Sendable {
    public var text: String
    public var subtitle: String
    public var orientation: BannerOrientation
    public var decoration: BannerDecoration
    public var invertColors: Bool

    public init(
        text: String = "GLASSPRINT",
        subtitle: String = "TM-m30 THERMAL BANNER",
        orientation: BannerOrientation = .sideways,
        decoration: BannerDecoration = .stars,
        invertColors: Bool = false
    ) {
        self.text = text
        self.subtitle = subtitle
        self.orientation = orientation
        self.decoration = decoration
        self.invertColors = invertColors
    }

    public static func defaultDocument(for language: AppLanguage) -> BannerDocument {
        switch language {
        case .english:
            return BannerDocument(
                text: "GLASSPRINT",
                subtitle: "TM-m30 THERMAL BANNER"
            )
        case .german:
            return BannerDocument(
                text: "WILLKOMMEN",
                subtitle: "TM-m30 THERMO-BANNER"
            )
        case .russian:
            return BannerDocument(
                text: "ДОБРО ПОЖАЛОВАТЬ",
                subtitle: "БАННЕР TM-m30"
            )
        }
    }
}

/// Pure-Foundation bitmap and ESC/POS generator for large thermal banners.
public enum ThermalBannerEngine {
    /// Maximum sideways banner length in dots to keep Bluetooth transfer times responsive.
    private static let maxStripLength = 2400

    /// Glyph grid dimensions in logical pixels.
    private static let glyphWidth = 5
    private static let glyphHeight = 7
    private static let glyphSpacing = 1
    private static let glyphAdvance = glyphWidth + glyphSpacing

    /// Renders `document` horizontally at the largest crisp integer scale that fits
    /// `paperWidth.dotWidth` vertically and `maxStripLength` horizontally, then rotates
    /// the bitmap 90° clockwise so `result.width == paperWidth.dotWidth`.
    public static func renderSidewaysBitmap(
        document: BannerDocument,
        paperWidth: PaperWidth
    ) -> MonochromeBitmap {
        let bannerHeight = paperWidth.dotWidth
        let outerMargin = paperWidth == .mm80 ? 10 : 8
        let horizontalPadding = paperWidth == .mm80 ? 40 : 28
        let hasDecoration = document.decoration != .clean
        let borderHeight = hasDecoration ? (paperWidth == .mm80 ? 42 : 30) : 0
        let borderGap = hasDecoration ? (paperWidth == .mm80 ? 18 : 12) : 0

        let innerTop = outerMargin + borderHeight + borderGap
        let innerBottom = bannerHeight - outerMargin - borderHeight - borderGap
        let innerHeight = max(glyphHeight, innerBottom - innerTop)
        let maxTextWidth = max(glyphWidth, maxStripLength - 2 * horizontalPadding)

        let mainText = normalizeSingleLine(document.text)
        let subText = normalizeSingleLine(document.subtitle)

        let subGap: Int
        let subScale: Int
        let subHeight: Int
        let subPixelWidth: Int
        if !subText.isEmpty {
            subGap = paperWidth == .mm80 ? 22 : 16
            let maxSubScale = paperWidth == .mm80 ? 8 : 6
            let subUnits = max(1, logicalTextWidth(for: subText))
            subScale = max(1, min(maxSubScale, maxTextWidth / subUnits))
            subHeight = subScale * glyphHeight
            subPixelWidth = subUnits * subScale
        } else {
            subGap = 0
            subScale = 0
            subHeight = 0
            subPixelWidth = 0
        }

        let availableMainHeight = max(glyphHeight, innerHeight - subHeight - (subText.isEmpty ? 0 : subGap))
        let mainScale: Int
        let mainHeight: Int
        let mainPixelWidth: Int
        if !mainText.isEmpty {
            let mainUnits = max(1, logicalTextWidth(for: mainText))
            let scaleByHeight = max(1, availableMainHeight / glyphHeight)
            let scaleByLength = max(1, maxTextWidth / mainUnits)
            mainScale = min(scaleByHeight, scaleByLength)
            mainHeight = mainScale * glyphHeight
            mainPixelWidth = mainUnits * mainScale
        } else {
            mainScale = 0
            mainHeight = 0
            mainPixelWidth = 0
        }

        let contentWidth = max(mainPixelWidth, subPixelWidth)
        let desiredLength = max(bannerHeight, contentWidth + 2 * horizontalPadding)
        let stripLength = min(maxStripLength, max(1, desiredLength))

        var canvas = HorizontalCanvas(width: stripLength, height: bannerHeight)

        if hasDecoration {
            drawBorder(
                on: &canvas,
                decoration: document.decoration,
                y: outerMargin,
                height: borderHeight,
                isTop: true
            )
            drawBorder(
                on: &canvas,
                decoration: document.decoration,
                y: bannerHeight - outerMargin - borderHeight,
                height: borderHeight,
                isTop: false
            )
        }

        let hasMain = !mainText.isEmpty
        let hasSub = !subText.isEmpty
        let totalContentHeight = mainHeight + (hasMain && hasSub ? subGap : 0) + subHeight
        let contentTop = innerTop + max(0, (innerHeight - totalContentHeight) / 2)

        if hasMain {
            let mainX = alignedStartX(
                contentWidth: mainPixelWidth,
                stripLength: stripLength,
                horizontalPadding: horizontalPadding
            )
            drawText(
                mainText,
                on: &canvas,
                startX: mainX,
                startY: contentTop,
                scale: mainScale
            )
        }

        if hasSub {
            let subY = contentTop + (hasMain ? mainHeight + subGap : 0)
            let subX = alignedStartX(
                contentWidth: subPixelWidth,
                stripLength: stripLength,
                horizontalPadding: horizontalPadding
            )
            drawText(
                subText,
                on: &canvas,
                startX: subX,
                startY: subY,
                scale: subScale
            )
        }

        let rotated = DitheringEngine.rotate90Clockwise(canvas.makeGrayscaleImage())
        return DitheringEngine.dither(
            rotated,
            algorithm: .threshold,
            options: ImageAdjustmentOptions(invert: document.invertColors)
        )
    }

    /// Builds a complete ESC/POS command stream for `document` using `settings`.
    public static func buildESCPOS(
        document: BannerDocument,
        settings: PrinterSettings
    ) -> Data {
        switch document.orientation {
        case .sideways:
            let bitmap = renderSidewaysBitmap(document: document, paperWidth: settings.paperWidth)
            return ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
                builder.initialize()
                builder.codePage(settings.codePage)
                builder.defaultLineSpacing()
                builder.alignment(.center)
                builder.rasterImage(bitmap, mode: .normal, maxBandHeight: 256)
                finalize(&builder, settings: settings)
            }

        case .stacked:
            return buildStackedESCPOS(document: document, settings: settings)
        }
    }

    // MARK: - Stacked Poster Layout

    private static func buildStackedESCPOS(
        document: BannerDocument,
        settings: PrinterSettings
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            let baseColumns = settings.paperWidth.charactersPerLineFontA
            let normalizedText = normalizeStackedText(document.text)
            let subtitle = normalizeSingleLine(document.subtitle)

            let scale = bestStackedScale(for: normalizedText, baseColumns: baseColumns)
            let scaleMultiplier = Int(scale.rawValue) + 1
            let scaledColumns = max(1, baseColumns / scaleMultiplier)
            let heightScale: TextSizeScale = scale == .x1 ? .x2 : scale

            builder.initialize()
            builder.codePage(settings.codePage)
            builder.defaultLineSpacing()
            builder.alignment(.center)

            if document.invertColors {
                builder.inverse(true)
            }

            appendStackedDecoration(document.decoration, isTop: true, columns: baseColumns, builder: &builder)
            builder.feed(lines: 1)

            let bannerLines: [String]
            if normalizedText.isEmpty {
                bannerLines = []
            } else {
                let rawLines = normalizedText.components(separatedBy: "\n")
                bannerLines = rawLines.flatMap { line in
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if trimmed.isEmpty {
                        return [""]
                    }
                    return TextLayoutEngine.wrap(trimmed, maxColumns: scaledColumns)
                }
            }

            if !bannerLines.isEmpty {
                builder.bold(true)
                builder.textSize(width: scale, height: heightScale)
                for line in bannerLines {
                    if document.invertColors && !line.isEmpty && line.count + 2 <= scaledColumns {
                        builder.line(" \(line) ", wrap: false)
                    } else {
                        builder.line(line, wrap: false)
                    }
                }
                builder.textSize(width: .x1, height: .x1)
                builder.bold(false)
            }

            if !subtitle.isEmpty {
                builder.feed(lines: 1)
                builder.bold(true)
                builder.line(subtitle, wrap: true)
                builder.bold(false)
            }

            builder.feed(lines: 1)
            appendStackedDecoration(document.decoration, isTop: false, columns: baseColumns, builder: &builder)

            if document.invertColors {
                builder.inverse(false)
            }

            finalize(&builder, settings: settings)
        }
    }

    private static func bestStackedScale(for text: String, baseColumns: Int) -> TextSizeScale {
        let words = text
            .components(separatedBy: CharacterSet.whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        let longestWord = words.map(\.count).max() ?? 0
        guard longestWord > 0 else { return .x4 }

        for candidate in [TextSizeScale.x4, .x3, .x2, .x1] {
            let multiplier = Int(candidate.rawValue) + 1
            if longestWord <= baseColumns / multiplier {
                return candidate
            }
        }
        return .x1
    }

    private static func appendStackedDecoration(
        _ decoration: BannerDecoration,
        isTop: Bool,
        columns: Int,
        builder: inout ESCPOSBuilder
    ) {
        switch decoration {
        case .clean:
            return
        case .stars:
            builder.line(repeatingPattern("* ", width: columns), wrap: false)
        case .stripes:
            let char: String = isTop ? "/" : "\\"
            builder.line(repeatingPattern(char, width: columns), wrap: false)
        case .checkered:
            builder.line(repeatingPattern("# ", width: columns), wrap: false)
            builder.line(repeatingPattern(" #", width: columns), wrap: false)
        case .arrows:
            let pattern = isTop ? ">>> " : "<<< "
            builder.line(repeatingPattern(pattern, width: columns), wrap: false)
        }
    }

    private static func repeatingPattern(_ pattern: String, width: Int) -> String {
        guard width > 0, !pattern.isEmpty else { return "" }
        let repeats = (width / pattern.count) + 1
        return String(String(repeating: pattern, count: repeats).prefix(width))
    }

    private static func finalize(_ builder: inout ESCPOSBuilder, settings: PrinterSettings) {
        if settings.extraFeedLinesBeforeCut > 0 {
            builder.feed(lines: settings.extraFeedLinesBeforeCut)
        }
        if settings.autoCut {
            builder.cut(mode: settings.cutMode)
        }
    }

    // MARK: - Text Normalization & Metrics

    private static func normalizeSingleLine(_ raw: String) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return uppercasePreservingSharpS(foldTypography(collapsed))
    }

    private static func normalizeStackedText(_ raw: String) -> String {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return uppercasePreservingSharpS(foldTypography(normalized))
    }

    private static func uppercasePreservingSharpS(_ input: String) -> String {
        let precomposed = input.precomposedStringWithCanonicalMapping
        var result = String()
        result.reserveCapacity(precomposed.count)
        for char in precomposed {
            if char == "ß" || char == "\u{1E9E}" {
                result.append("ß")
            } else {
                result.append(contentsOf: String(char).uppercased())
            }
        }
        return result
    }

    private static func foldTypography(_ input: String) -> String {
        var result = String()
        result.reserveCapacity(input.count)
        for char in input {
            switch char {
            case "\u{2018}", "\u{2019}", "\u{201A}", "\u{201B}":
                result.append("'")
            case "\u{201C}", "\u{201D}", "\u{201E}", "\u{201F}":
                result.append("\"")
            case "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}", "\u{2212}":
                result.append("-")
            case "\u{00A0}":
                result.append(" ")
            default:
                result.append(char)
            }
        }
        return result
    }

    private static func logicalTextWidth(for text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        return text.count * glyphAdvance - glyphSpacing
    }

    private static func alignedStartX(
        contentWidth: Int,
        stripLength: Int,
        horizontalPadding: Int
    ) -> Int {
        if contentWidth + 2 * horizontalPadding <= stripLength {
            return (stripLength - contentWidth) / 2
        }
        return horizontalPadding
    }

    // MARK: - Bitmap Text & Decoration Drawing

    private static func drawText(
        _ text: String,
        on canvas: inout HorizontalCanvas,
        startX: Int,
        startY: Int,
        scale: Int
    ) {
        guard scale > 0 else { return }
        var cursorX = startX

        for char in text {
            if cursorX >= canvas.width {
                break
            }
            let glyph = glyphRows(for: char)
            for row in 0..<glyphHeight {
                let bits = glyph[row]
                if bits == 0 { continue }
                let py = startY + row * scale
                for col in 0..<glyphWidth where (bits & (0x10 >> col)) != 0 {
                    canvas.fillRect(
                        x: cursorX + col * scale,
                        y: py,
                        width: scale,
                        height: scale
                    )
                }
            }
            cursorX += glyphAdvance * scale
        }
    }

    private static func drawBorder(
        on canvas: inout HorizontalCanvas,
        decoration: BannerDecoration,
        y: Int,
        height: Int,
        isTop: Bool
    ) {
        guard height > 0 else { return }
        let width = canvas.width
        let railThickness = max(2, height / 14)

        switch decoration {
        case .clean:
            return

        case .stars:
            // Alternating bold 9x9 stars and small centered diamonds across the border band.
            let starSize = 9
            let starScale = max(2, height / starSize)
            let drawnStarHeight = starSize * starScale
            let starY = y + (height - drawnStarHeight) / 2
            let diamondStep = drawnStarHeight + max(18, starScale * 5)
            let startOffset = isTop ? max(8, starScale * 2) : max(8, starScale * 2 + diamondStep / 2)

            canvas.fillRect(x: 0, y: isTop ? y + height - railThickness : y, width: width, height: railThickness)

            var centerX = startOffset + drawnStarHeight / 2
            while centerX - drawnStarHeight / 2 < width {
                let originX = centerX - drawnStarHeight / 2
                for row in 0..<starSize {
                    let bits = starMask9x9[row]
                    let py = starY + row * starScale
                    for col in 0..<starSize where (bits & (0x100 >> col)) != 0 {
                        canvas.fillRect(
                            x: originX + col * starScale,
                            y: py,
                            width: starScale,
                            height: starScale
                        )
                    }
                }

                // Small accent diamond between stars.
                let midX = centerX + diamondStep / 2
                let midY = y + height / 2
                let radius = max(3, height / 7)
                if midX + radius < width {
                    for dy in -radius...radius {
                        let span = radius - abs(dy)
                        canvas.fillRect(x: midX - span, y: midY + dy, width: span * 2 + 1, height: 1)
                    }
                }

                centerX += diamondStep
            }

        case .stripes:
            canvas.fillRect(x: 0, y: y, width: width, height: railThickness)
            canvas.fillRect(x: 0, y: y + height - railThickness, width: width, height: railThickness)

            let innerY = y + railThickness
            let innerH = max(1, height - 2 * railThickness)
            let period = max(18, (height * 3) / 4)
            let stripeWidth = period / 2
            let slope = isTop ? 1 : -1

            for row in 0..<innerH {
                let py = innerY + row
                let shift = row * slope
                for px in 0..<width {
                    let phase = ((px + shift) % period + period) % period
                    if phase < stripeWidth {
                        canvas.setBlack(x: px, y: py)
                    }
                }
            }

        case .checkered:
            canvas.fillRect(x: 0, y: y, width: width, height: railThickness)
            canvas.fillRect(x: 0, y: y + height - railThickness, width: width, height: railThickness)

            let innerY = y + railThickness
            let innerH = max(1, height - 2 * railThickness)
            let rows = 3
            let cellSize = max(4, innerH / rows)
            let gridHeight = cellSize * rows
            let offsetY = innerY + (innerH - gridHeight) / 2

            var col = 0
            var x = 0
            while x < width {
                let w = min(cellSize, width - x)
                for row in 0..<rows where (row + col + (isTop ? 0 : 1)) % 2 == 0 {
                    canvas.fillRect(x: x, y: offsetY + row * cellSize, width: w, height: cellSize)
                }
                x += cellSize
                col += 1
            }

        case .arrows:
            canvas.fillRect(x: 0, y: y, width: width, height: railThickness)
            canvas.fillRect(x: 0, y: y + height - railThickness, width: width, height: railThickness)

            let innerY = y + railThickness + 2
            let innerH = max(5, height - 2 * railThickness - 4)
            let halfH = innerH / 2
            let stroke = max(4, innerH / 3)
            let period = max(24, halfH + stroke + max(10, innerH / 2))

            for row in 0..<innerH {
                let py = innerY + row
                let distFromCenter = abs(row - halfH)
                // Top chevrons point right (>>>), bottom chevrons also point right to match reading flow.
                let chevronOffset = halfH - distFromCenter
                for px in 0..<width {
                    let phase = ((px - chevronOffset) % period + period) % period
                    if phase < stroke {
                        canvas.setBlack(x: px, y: py)
                    }
                }
            }
        }
    }

    // MARK: - Built-in 5×7 Bitmap Glyph Table & Star Mask

    /// 9×9 symmetric star bitmap (bit 8 = left column, bit 0 = right column).
    private static let starMask9x9: [UInt16] = [
        0b000010000,
        0b000010000,
        0b000111000,
        0b111111111,
        0b011111110,
        0b001111100,
        0b011101110,
        0b110000011,
        0b000000000
    ]

    private static func glyphRows(for character: Character) -> [UInt8] {
        glyphTable[character] ?? glyphTable[" "]!
    }

    /// Complete 5×7 bitmap glyph table covering `A-Z`, `0-9`, space, and common punctuation.
    /// Each row uses the lower 5 bits (`0x10` = leftmost column, `0x01` = rightmost column).
    private static let glyphTable: [Character: [UInt8]] = [
        // Space
        " ": [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],

        // Uppercase Letters A-Z
        "A": [0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
        "B": [0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E],
        "C": [0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E],
        "D": [0x1C, 0x12, 0x11, 0x11, 0x11, 0x12, 0x1C],
        "E": [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F],
        "F": [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10],
        "G": [0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F],
        "H": [0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
        "I": [0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E],
        "J": [0x07, 0x02, 0x02, 0x02, 0x12, 0x12, 0x0C],
        "K": [0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11],
        "L": [0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F],
        "M": [0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11],
        "N": [0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11],
        "O": [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
        "P": [0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10],
        "Q": [0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D],
        "R": [0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11],
        "S": [0x0F, 0x10, 0x10, 0x0E, 0x01, 0x01, 0x1E],
        "T": [0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04],
        "U": [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
        "V": [0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04],
        "W": [0x11, 0x11, 0x11, 0x15, 0x15, 0x1B, 0x11],
        "X": [0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11],
        "Y": [0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04],
        "Z": [0x1F, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1F],

        // Digits 0-9
        "0": [0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E],
        "1": [0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E],
        "2": [0x0E, 0x11, 0x01, 0x02, 0x04, 0x08, 0x1F],
        "3": [0x1E, 0x01, 0x01, 0x0E, 0x01, 0x01, 0x1E],
        "4": [0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02],
        "5": [0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E],
        "6": [0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E],
        "7": [0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08],
        "8": [0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E],
        "9": [0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C],

        // Required Common Punctuation: ! ? . , : - _ / & + ' " ( ) # @ * = %
        "!": [0x04, 0x04, 0x04, 0x04, 0x04, 0x00, 0x04],
        "?": [0x0E, 0x11, 0x01, 0x02, 0x04, 0x00, 0x04],
        ".": [0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C],
        ",": [0x00, 0x00, 0x00, 0x00, 0x06, 0x04, 0x08],
        ":": [0x00, 0x0C, 0x0C, 0x00, 0x0C, 0x0C, 0x00],
        "-": [0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00],
        "_": [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F],
        "/": [0x01, 0x02, 0x02, 0x04, 0x08, 0x08, 0x10],
        "&": [0x0C, 0x12, 0x14, 0x08, 0x15, 0x12, 0x0D],
        "+": [0x00, 0x04, 0x04, 0x1F, 0x04, 0x04, 0x00],
        "'": [0x04, 0x04, 0x08, 0x00, 0x00, 0x00, 0x00],
        "\"": [0x0A, 0x0A, 0x14, 0x00, 0x00, 0x00, 0x00],
        "(": [0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02],
        ")": [0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08],
        "#": [0x0A, 0x0A, 0x1F, 0x0A, 0x1F, 0x0A, 0x0A],
        "@": [0x0E, 0x11, 0x17, 0x15, 0x17, 0x10, 0x0E],
        "*": [0x00, 0x04, 0x15, 0x0E, 0x15, 0x04, 0x00],
        "=": [0x00, 0x00, 0x1F, 0x00, 0x1F, 0x00, 0x00],
        "%": [0x18, 0x19, 0x02, 0x04, 0x08, 0x13, 0x03],

        // Helpful Extra Punctuation
        ";": [0x00, 0x06, 0x06, 0x00, 0x06, 0x04, 0x08],
        "$": [0x04, 0x0F, 0x14, 0x0E, 0x05, 0x1E, 0x04],
        "<": [0x02, 0x04, 0x08, 0x10, 0x08, 0x04, 0x02],
        ">": [0x08, 0x04, 0x02, 0x01, 0x02, 0x04, 0x08],
        "[": [0x0E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x0E],
        "]": [0x0E, 0x02, 0x02, 0x02, 0x02, 0x02, 0x0E],

        // German Umlauts & Sharp S
        "Ä": [0x0A, 0x00, 0x0E, 0x11, 0x1F, 0x11, 0x11],
        "Ö": [0x0A, 0x00, 0x0E, 0x11, 0x11, 0x11, 0x0E],
        "Ü": [0x0A, 0x00, 0x11, 0x11, 0x11, 0x11, 0x0E],
        "ß": [0x0E, 0x11, 0x12, 0x14, 0x12, 0x11, 0x16],

        // Russian Cyrillic Uppercase (А-Я + Ё)
        "А": [0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
        "Б": [0x1F, 0x10, 0x10, 0x1E, 0x11, 0x11, 0x1E],
        "В": [0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E],
        "Г": [0x1F, 0x10, 0x10, 0x10, 0x10, 0x10, 0x10],
        "Д": [0x0E, 0x0A, 0x0A, 0x0A, 0x0A, 0x1F, 0x11],
        "Е": [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F],
        "Ё": [0x0A, 0x00, 0x1F, 0x10, 0x1E, 0x10, 0x1F],
        "Ж": [0x15, 0x15, 0x0E, 0x04, 0x0E, 0x15, 0x15],
        "З": [0x0E, 0x11, 0x01, 0x06, 0x01, 0x11, 0x0E],
        "И": [0x11, 0x11, 0x13, 0x15, 0x19, 0x11, 0x11],
        "Й": [0x0A, 0x04, 0x11, 0x13, 0x15, 0x19, 0x11],
        "К": [0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11],
        "Л": [0x07, 0x09, 0x09, 0x09, 0x09, 0x09, 0x11],
        "М": [0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11],
        "Н": [0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
        "О": [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
        "П": [0x1F, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11],
        "Р": [0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10],
        "С": [0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E],
        "Т": [0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04],
        "У": [0x11, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C],
        "Ф": [0x04, 0x0E, 0x15, 0x15, 0x15, 0x0E, 0x04],
        "Х": [0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11],
        "Ц": [0x12, 0x12, 0x12, 0x12, 0x12, 0x1F, 0x01],
        "Ч": [0x11, 0x11, 0x11, 0x0F, 0x01, 0x01, 0x01],
        "Ш": [0x15, 0x15, 0x15, 0x15, 0x15, 0x15, 0x1F],
        "Щ": [0x15, 0x15, 0x15, 0x15, 0x15, 0x1F, 0x01],
        "Ъ": [0x18, 0x08, 0x08, 0x0E, 0x09, 0x09, 0x0E],
        "Ы": [0x11, 0x11, 0x11, 0x1D, 0x15, 0x15, 0x1D],
        "Ь": [0x10, 0x10, 0x10, 0x1E, 0x11, 0x11, 0x1E],
        "Э": [0x0E, 0x11, 0x01, 0x07, 0x01, 0x11, 0x0E],
        "Ю": [0x12, 0x15, 0x15, 0x1D, 0x15, 0x15, 0x12],
        "Я": [0x0F, 0x11, 0x11, 0x0F, 0x05, 0x09, 0x11]
    ]
}

// MARK: - 8-bit Grayscale Horizontal Canvas

private struct HorizontalCanvas {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    init(width: Int, height: Int) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.pixels = [UInt8](repeating: 255, count: self.width * self.height)
    }

    mutating func setBlack(x: Int, y: Int) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        pixels[y * width + x] = 0
    }

    mutating func fillRect(x: Int, y: Int, width rectW: Int, height rectH: Int) {
        let x0 = max(0, x)
        let y0 = max(0, y)
        let x1 = min(width, x + rectW)
        let y1 = min(height, y + rectH)
        guard x0 < x1, y0 < y1 else { return }

        for py in y0..<y1 {
            let rowBase = py * width
            for px in x0..<x1 {
                pixels[rowBase + px] = 0
            }
        }
    }

    func makeGrayscaleImage() -> GrayscaleImage {
        GrayscaleImage(width: width, height: height, pixels: pixels)
    }
}
