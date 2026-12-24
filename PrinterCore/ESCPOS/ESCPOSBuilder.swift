import Foundation

/// Composable value-type builder for Epson TM-m30 ESC/POS byte streams.
public struct ESCPOSBuilder: Sendable {
    public let paperWidth: PaperWidth
    public private(set) var buffer: Data
    public private(set) var currentCodePage: ESCPOSCodePage

    private var currentFont: TextFont
    private var currentWidthScale: TextSizeScale

    public init(paperWidth: PaperWidth = .mm80) {
        self.paperWidth = paperWidth
        self.buffer = Data()
        self.currentCodePage = .cp437
        self.currentFont = .fontA
        self.currentWidthScale = .x1
    }

    /// Convenience factory that executes `configure` on a fresh builder and returns the raw bytes.
    public static func build(
        paperWidth: PaperWidth = .mm80,
        _ configure: (inout ESCPOSBuilder) throws -> Void
    ) rethrows -> Data {
        var builder = ESCPOSBuilder(paperWidth: paperWidth)
        try configure(&builder)
        return builder.build()
    }

    /// Repeats `configure` `copies` times (clamped to `1...10`) into a single ESC/POS payload.
    /// Each copy runs on a fresh builder so styling/code page state never leaks across copies.
    public static func buildCopies(
        copies: Int,
        paperWidth: PaperWidth = .mm80,
        _ configure: (inout ESCPOSBuilder) throws -> Void
    ) rethrows -> Data {
        let clampedCopies = min(max(copies, 1), 10)
        var combined = Data()
        for _ in 0..<clampedCopies {
            var builder = ESCPOSBuilder(paperWidth: paperWidth)
            try configure(&builder)
            combined.append(builder.build())
        }
        return combined
    }

    // MARK: - Printer State & Formatting

    /// Initializes the printer and clears line buffer settings (`ESC @`).
    public mutating func initialize() {
        currentCodePage = .cp437
        currentFont = .fontA
        currentWidthScale = .x1
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x40])
    }

    /// Selects the active character code page (`ESC t n`, or `FS ( C` for UTF-8).
    public mutating func codePage(_ page: ESCPOSCodePage) {
        currentCodePage = page
        if page == .utf8 {
            buffer.append(contentsOf: [ESCPOSControlByte.fs, 0x28, 0x43, 0x02, 0x00, 0x30, 0x02])
        } else {
            buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x74, page.rawValue])
        }
    }

    /// Sets horizontal justification (`ESC a n`).
    public mutating func alignment(_ alignment: TextAlignment) {
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x61, alignment.rawValue])
    }

    /// Selects resident bitmap font (`ESC M n`).
    public mutating func font(_ font: TextFont) {
        currentFont = font
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x4D, font.rawValue])
    }

    /// Enables or disables emphasized bold text (`ESC E n`).
    public mutating func bold(_ enabled: Bool) {
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x45, enabled ? 1 : 0])
    }

    /// Selects underline mode (`ESC - n`).
    public mutating func underline(_ style: UnderlineStyle) {
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x2D, style.rawValue])
    }

    /// Enables or disables white-on-black reverse printing (`GS B n`).
    public mutating func inverse(_ enabled: Bool) {
        buffer.append(contentsOf: [ESCPOSControlByte.gs, 0x42, enabled ? 1 : 0])
    }

    /// Sets horizontal and vertical character magnification (`GS ! ((w << 4) | h)`).
    public mutating func textSize(width: TextSizeScale, height: TextSizeScale) {
        currentWidthScale = width
        let sizeByte = (width.rawValue << 4) | height.rawValue
        buffer.append(contentsOf: [ESCPOSControlByte.gs, 0x21, sizeByte])
    }

    /// Restores default line spacing (`ESC 2`).
    public mutating func defaultLineSpacing() {
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x32])
    }

    /// Sets line spacing to `dots` vertical dots (`ESC 3 n`).
    public mutating func lineSpacing(_ dots: UInt8) {
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x33, dots])
    }

    // MARK: - Text & Layout

    /// Encodes and appends `string`, optionally wrapping to the active column width.
    public mutating func text(_ string: String, wrap: Bool = true) {
        let output: String
        if wrap {
            output = TextLayoutEngine.wrap(string, maxColumns: activeColumnCount).joined(separator: "\n")
        } else {
            output = string
        }
        buffer.append(TextLayoutEngine.encodeText(output, codePage: currentCodePage))
    }

    /// Appends `string` followed by a line feed (`0x0A`).
    public mutating func line(_ string: String = "", wrap: Bool = true) {
        if !string.isEmpty {
            text(string, wrap: wrap)
        }
        buffer.append(ESCPOSControlByte.lf)
    }

    /// Appends a single two-column row aligned to the left and right edges.
    public mutating func columns(left: String, right: String) {
        let formatted = TextLayoutEngine.formatColumns(
            left: left,
            right: right,
            totalColumns: activeColumnCount
        )
        line(formatted, wrap: false)
    }

    /// Appends a full-width horizontal divider line.
    public mutating func horizontalRule(character: Character = "-") {
        let rule = TextLayoutEngine.horizontalRule(columns: activeColumnCount, character: character)
        line(rule, wrap: false)
    }

    /// Renders lightweight markdown blocks using ESC/POS styling commands.
    public mutating func markdownLite(_ source: String) {
        let blocks = TextLayoutEngine.parseMarkdownLite(source)
        for block in blocks {
            switch block {
            case .heading(let content):
                bold(true)
                textSize(width: .x2, height: .x2)
                line(content)
                textSize(width: .x1, height: .x1)
                bold(false)
            case .paragraph(let content):
                line(content)
            case .boldLine(let content):
                bold(true)
                line(content)
                bold(false)
            case .checklistItem(let itemText, let isChecked):
                let marker = isChecked ? "[x]" : "[ ]"
                line("\(marker) \(itemText)")
            case .bulletItem(let itemText):
                line("* \(itemText)")
            case .keyValue(let left, let right):
                columns(left: left, right: right)
            case .divider:
                horizontalRule()
            case .blankLine:
                line()
            }
        }
    }

    // MARK: - Graphics & Codes

    /// Appends banded `GS v 0` raster image commands for `bitmap`.
    public mutating func rasterImage(
        _ bitmap: MonochromeBitmap,
        mode: RasterPrintMode = .normal,
        maxBandHeight: Int = 256
    ) {
        raw(RasterEncoder.encodeGSv0(bitmap: bitmap, mode: mode, maxBandHeight: maxBandHeight))
    }

    /// Appends a `GS ( k` QR code sequence.
    public mutating func qrCode(
        _ content: String,
        moduleSize: UInt8 = 6,
        errorCorrection: QRErrorCorrection = .medium
    ) {
        raw(QRAndBarcodeBuilder.qrCodeCommands(
            content: content,
            moduleSize: moduleSize,
            errorCorrection: errorCorrection
        ))
    }

    /// Validates and appends a `GS k` 1D barcode sequence.
    public mutating func barcode(
        _ content: String,
        symbology: BarcodeSymbology,
        height: UInt8 = 80,
        moduleWidth: UInt8 = 2,
        hriPosition: BarcodeHRIPosition = .below
    ) throws {
        let data = try QRAndBarcodeBuilder.barcodeCommands(
            content: content,
            symbology: symbology,
            height: height,
            moduleWidth: moduleWidth,
            hriPosition: hriPosition
        )
        raw(data)
    }

    // MARK: - Feed, Cutter, Drawer & Raw Bytes

    /// Feeds the paper forward by `lines` lines (`ESC d n`).
    public mutating func feed(lines: UInt8) {
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x64, lines])
    }

    /// Feeds and cuts the paper (`GS V 66 n` for partial cut, `GS V 65 n` for full cut).
    public mutating func cut(mode: CutMode = .partial, feedMotionUnits: UInt8 = 0) {
        let modeByte: UInt8 = (mode == .partial) ? 0x42 : 0x41
        buffer.append(contentsOf: [ESCPOSControlByte.gs, 0x56, modeByte, feedMotionUnits])
    }

    /// Sends a drawer kick pulse (`ESC p m t1 t2`).
    public mutating func openCashDrawer(
        pin: CashDrawerPin = .pin2,
        onTimeUnits: UInt8 = 25,
        offTimeUnits: UInt8 = 250
    ) {
        buffer.append(contentsOf: [ESCPOSControlByte.esc, 0x70, pin.rawValue, onTimeUnits, offTimeUnits])
    }

    /// Appends raw ESC/POS bytes directly to the buffer.
    public mutating func raw(_ bytes: [UInt8]) {
        buffer.append(contentsOf: bytes)
    }

    /// Appends raw ESC/POS data directly to the buffer.
    public mutating func raw(_ data: Data) {
        buffer.append(data)
    }

    /// Returns the accumulated ESC/POS command stream.
    public func build() -> Data {
        buffer
    }

    // MARK: - Private Helpers

    private var activeColumnCount: Int {
        let baseColumns: Int
        switch currentFont {
        case .fontA:
            baseColumns = paperWidth.charactersPerLineFontA
        case .fontB:
            baseColumns = paperWidth.charactersPerLineFontB
        }
        let scale = Int(currentWidthScale.rawValue) + 1
        return max(1, baseColumns / scale)
    }
}
