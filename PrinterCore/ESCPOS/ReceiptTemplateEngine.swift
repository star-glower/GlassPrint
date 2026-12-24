import Foundation

public enum BuiltInTemplateKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case dailyTodo
    case kitchenTicket
    case wifiGuestCard
    case blankReceipt

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dailyTodo: "Daily To-Do"
        case .kitchenTicket: "Kitchen Ticket"
        case .wifiGuestCard: "Wi-Fi Guest Card"
        case .blankReceipt: "Blank Receipt"
        }
    }

    public var subtitle: String {
        switch self {
        case .dailyTodo: "Tear-off desk checklist"
        case .kitchenTicket: "Bold order & prep slip"
        case .wifiGuestCard: "Scannable network login"
        case .blankReceipt: "Start from a clean roll"
        }
    }

    public var icon: String {
        switch self {
        case .dailyTodo: "checklist"
        case .kitchenTicket: "fork.knife"
        case .wifiGuestCard: "wifi"
        case .blankReceipt: "doc.plaintext"
        }
    }
}

public struct ReceiptLineItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var label: String
    public var value: String
    public var isChecked: Bool

    public init(
        id: UUID = UUID(),
        label: String,
        value: String = "",
        isChecked: Bool = false
    ) {
        self.id = id
        self.label = label
        self.value = value
        self.isChecked = isChecked
    }
}

public struct ReceiptTemplateDocument: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var kind: BuiltInTemplateKind
    public var title: String
    public var subtitle: String
    public var items: [ReceiptLineItem]
    public var footerNote: String
    public var wifiSSID: String
    public var wifiPassword: String
    public var wifiSecurity: WiFiSecurityType
    public var includeTimestamp: Bool
    public var includeQRCode: Bool
    public var qrPayload: String

    public init(
        id: UUID = UUID(),
        kind: BuiltInTemplateKind,
        title: String,
        subtitle: String = "",
        items: [ReceiptLineItem] = [],
        footerNote: String = "",
        wifiSSID: String = "",
        wifiPassword: String = "",
        wifiSecurity: WiFiSecurityType = .wpa,
        includeTimestamp: Bool = true,
        includeQRCode: Bool = false,
        qrPayload: String = ""
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.items = items
        self.footerNote = footerNote
        self.wifiSSID = wifiSSID
        self.wifiPassword = wifiPassword
        self.wifiSecurity = wifiSecurity
        self.includeTimestamp = includeTimestamp
        self.includeQRCode = includeQRCode
        self.qrPayload = qrPayload
    }

    public static func preset(_ kind: BuiltInTemplateKind) -> ReceiptTemplateDocument {
        switch kind {
        case .dailyTodo:
            ReceiptTemplateDocument(
                kind: .dailyTodo,
                title: "DAILY FOCUS",
                subtitle: "Top priorities for today",
                items: [
                    ReceiptLineItem(label: "Review morning schedule", value: "09:00", isChecked: false),
                    ReceiptLineItem(label: "Clear urgent inbox items", value: "P1", isChecked: false),
                    ReceiptLineItem(label: "Deep work block", value: "2h", isChecked: false),
                    ReceiptLineItem(label: "Send afternoon wrap-up", value: "16:30", isChecked: false)
                ],
                footerNote: "One thing at a time.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case .kitchenTicket:
            ReceiptTemplateDocument(
                kind: .kitchenTicket,
                title: "ORDER #042",
                subtitle: "Table 4 - Dine In",
                items: [
                    ReceiptLineItem(label: "2x Espresso Tonic", value: "BAR"),
                    ReceiptLineItem(label: "1x Sourdough Toast", value: "HOT"),
                    ReceiptLineItem(label: "1x Almond Croissant", value: "WARM"),
                    ReceiptLineItem(label: "No ice on tonic #2", value: "NOTE")
                ],
                footerNote: "Please expedite when ready.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case .wifiGuestCard:
            ReceiptTemplateDocument(
                kind: .wifiGuestCard,
                title: "GUEST WI-FI",
                subtitle: "Scan below to join",
                items: [],
                footerNote: "Welcome! Ask if you need help.",
                wifiSSID: "StudioGuest",
                wifiPassword: "WarmWelcome24",
                wifiSecurity: .wpa,
                includeTimestamp: false,
                includeQRCode: true
            )
        case .blankReceipt:
            ReceiptTemplateDocument(
                kind: .blankReceipt,
                title: "NEW NOTE",
                subtitle: "",
                items: [],
                footerNote: "",
                includeTimestamp: true,
                includeQRCode: false
            )
        }
    }
}

public enum ReceiptTemplateEngine {
    public static func buildESCPOS(
        document: ReceiptTemplateDocument,
        settings: PrinterSettings,
        now: Date = Date()
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)

            let title = document.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let subtitle = document.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let footer = document.footerNote.trimmingCharacters(in: .whitespacesAndNewlines)

            switch document.kind {
            case .dailyTodo:
                if !title.isEmpty {
                    builder.alignment(.center)
                    builder.bold(true)
                    builder.textSize(width: .x1, height: .x2)
                    builder.line(title)
                    builder.textSize(width: .x1, height: .x1)
                    builder.bold(false)
                }
                if !subtitle.isEmpty {
                    builder.alignment(.center)
                    builder.line(subtitle)
                }
                if document.includeTimestamp {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(formatTimestamp(now))
                    builder.font(.fontA)
                }
                builder.alignment(.left)
                builder.horizontalRule(character: "=")

                for item in document.items {
                    let marker = item.isChecked ? "[x]" : "[ ]"
                    let entry = "\(marker) \(item.label)"
                    if item.value.isEmpty {
                        builder.line(entry)
                    } else {
                        builder.columns(left: entry, right: item.value)
                    }
                }

                builder.horizontalRule(character: "-")
                appendOptionalQR(document: document, builder: &builder)
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.line(footer)
                }

            case .kitchenTicket:
                if !title.isEmpty {
                    builder.alignment(.center)
                    builder.inverse(true)
                    builder.bold(true)
                    builder.textSize(width: .x2, height: .x2)
                    builder.line(" \(title) ")
                    builder.textSize(width: .x1, height: .x1)
                    builder.bold(false)
                    builder.inverse(false)
                }
                if !subtitle.isEmpty {
                    builder.alignment(.center)
                    builder.bold(true)
                    builder.line(subtitle)
                    builder.bold(false)
                }
                if document.includeTimestamp {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(formatTimestamp(now))
                    builder.font(.fontA)
                }
                builder.alignment(.left)
                builder.horizontalRule(character: "=")

                builder.bold(true)
                for item in document.items {
                    if item.value.isEmpty {
                        builder.line(item.label)
                    } else {
                        builder.columns(left: item.label, right: item.value)
                    }
                }
                builder.bold(false)

                builder.horizontalRule(character: "=")
                appendOptionalQR(document: document, builder: &builder)
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.line(footer)
                }

            case .wifiGuestCard:
                if !title.isEmpty {
                    builder.alignment(.center)
                    builder.bold(true)
                    builder.textSize(width: .x2, height: .x2)
                    builder.line(title)
                    builder.textSize(width: .x1, height: .x1)
                    builder.bold(false)
                }
                if !subtitle.isEmpty {
                    builder.alignment(.center)
                    builder.line(subtitle)
                }
                builder.alignment(.left)
                builder.horizontalRule(character: "=")

                builder.columns(left: "Network", right: document.wifiSSID)
                let displayedPassword = document.wifiSecurity == .none ? "(Open)" : document.wifiPassword
                builder.columns(left: "Password", right: displayedPassword)
                builder.columns(left: "Security", right: document.wifiSecurity.displayName)

                builder.horizontalRule(character: "-")

                if document.includeQRCode {
                    let trimmedPayload = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
                    let payload = trimmedPayload.isEmpty
                        ? QRAndBarcodeBuilder.wifiPayload(
                            ssid: document.wifiSSID,
                            password: document.wifiPassword,
                            security: document.wifiSecurity
                        )
                        : trimmedPayload
                    builder.alignment(.center)
                    builder.feed(lines: 1)
                    builder.qrCode(payload, moduleSize: 6, errorCorrection: .medium)
                    builder.feed(lines: 1)
                }

                if document.includeTimestamp {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(formatTimestamp(now))
                    builder.font(.fontA)
                }
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.line(footer)
                }

            case .blankReceipt:
                if !title.isEmpty {
                    builder.alignment(.center)
                    builder.bold(true)
                    builder.textSize(width: .x1, height: .x2)
                    builder.line(title)
                    builder.textSize(width: .x1, height: .x1)
                    builder.bold(false)
                }
                if !subtitle.isEmpty {
                    builder.alignment(.center)
                    builder.line(subtitle)
                }
                if document.includeTimestamp {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(formatTimestamp(now))
                    builder.font(.fontA)
                }
                builder.alignment(.left)
                if !title.isEmpty || !subtitle.isEmpty || document.includeTimestamp {
                    builder.horizontalRule(character: "-")
                }

                for item in document.items {
                    if item.isChecked {
                        let entry = "[x] \(item.label)"
                        if item.value.isEmpty {
                            builder.line(entry)
                        } else {
                            builder.columns(left: entry, right: item.value)
                        }
                    } else if !item.value.isEmpty {
                        builder.columns(left: item.label, right: item.value)
                    } else {
                        builder.line(item.label)
                    }
                }

                appendOptionalQR(document: document, builder: &builder)
                if !footer.isEmpty {
                    if !document.items.isEmpty {
                        builder.horizontalRule(character: "-")
                    }
                    builder.alignment(.center)
                    builder.line(footer)
                }
            }

            finalize(&builder, settings: settings)
        }
    }

    public static func buildQuickNoteESCPOS(
        title: String,
        body: String,
        includeTimestamp: Bool,
        settings: PrinterSettings,
        now: Date = Date()
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)

            let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty {
                builder.alignment(.center)
                builder.bold(true)
                builder.textSize(width: .x1, height: .x2)
                builder.line(trimmedTitle)
                builder.textSize(width: .x1, height: .x1)
                builder.bold(false)
                builder.alignment(.left)
                builder.horizontalRule(character: "=")
            }

            if includeTimestamp {
                builder.alignment(.center)
                builder.font(.fontB)
                builder.line(formatTimestamp(now))
                builder.font(.fontA)
                builder.feed(lines: 1)
            }

            builder.alignment(.left)
            if !body.isEmpty {
                builder.markdownLite(body)
            }

            finalize(&builder, settings: settings)
        }
    }

    public static func buildQRLabelESCPOS(
        headline: String,
        subtitle: String,
        qrPayload: String?,
        barcodePayload: String?,
        barcodeSymbology: BarcodeSymbology,
        footer: String,
        settings: PrinterSettings
    ) throws -> Data {
        try ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)
            builder.alignment(.center)

            let trimmedHeadline = headline.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedHeadline.isEmpty {
                builder.bold(true)
                builder.textSize(width: .x1, height: .x2)
                builder.line(trimmedHeadline)
                builder.textSize(width: .x1, height: .x1)
                builder.bold(false)
            }

            let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSubtitle.isEmpty {
                builder.line(trimmedSubtitle)
            }

            if let qrPayload {
                let trimmedQR = qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedQR.isEmpty {
                    builder.feed(lines: 1)
                    builder.qrCode(trimmedQR, moduleSize: 6, errorCorrection: .medium)
                    builder.feed(lines: 1)
                }
            }

            if let barcodePayload {
                let trimmedBarcode = barcodePayload.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedBarcode.isEmpty {
                    builder.feed(lines: 1)
                    try builder.barcode(
                        trimmedBarcode,
                        symbology: barcodeSymbology,
                        height: 80,
                        moduleWidth: 2,
                        hriPosition: .below
                    )
                    builder.feed(lines: 1)
                }
            }

            let trimmedFooter = footer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedFooter.isEmpty {
                builder.alignment(.left)
                builder.horizontalRule(character: "-")
                builder.alignment(.center)
                builder.font(.fontB)
                builder.line(trimmedFooter)
                builder.font(.fontA)
            }

            finalize(&builder, settings: settings)
        }
    }

    public static func buildPhotoESCPOS(
        bitmap: MonochromeBitmap,
        caption: String,
        showBorderFrame: Bool,
        settings: PrinterSettings
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)
            builder.alignment(.center)

            let imageToPrint = showBorderFrame ? framedBitmap(bitmap, thickness: 3) : bitmap
            builder.rasterImage(imageToPrint, mode: .normal, maxBandHeight: 256)

            let trimmedCaption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedCaption.isEmpty {
                builder.feed(lines: 1)
                builder.bold(true)
                builder.line(trimmedCaption)
                builder.bold(false)
            }

            finalize(&builder, settings: settings)
        }
    }

    public static func buildTestPageESCPOS(
        printerName: String,
        endpointSummary: String,
        settings: PrinterSettings,
        now: Date = Date()
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)

            builder.alignment(.center)
            builder.inverse(true)
            builder.bold(true)
            builder.textSize(width: .x2, height: .x2)
            builder.line(" GLASSPRINT ")
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)
            builder.inverse(false)
            builder.line("Diagnostic Test Slip")
            builder.alignment(.left)
            builder.horizontalRule(character: "=")

            builder.columns(left: "Printer", right: printerName)
            builder.columns(left: "Endpoint", right: endpointSummary)
            builder.columns(left: "Paper", right: settings.paperWidth.displayName)
            builder.columns(
                left: "Columns A/B",
                right: "\(settings.paperWidth.charactersPerLineFontA)/\(settings.paperWidth.charactersPerLineFontB)"
            )
            builder.columns(left: "Code Page", right: settings.codePage.displayName)
            builder.columns(left: "Auto Cut", right: settings.autoCut ? settings.cutMode.displayName : "Off")
            builder.columns(left: "Dithering", right: settings.defaultDithering.displayName)
            builder.columns(left: "Density Hint", right: "\(settings.printDensityHint)%")
            builder.columns(left: "Timestamp", right: formatTimestamp(now))

            builder.horizontalRule(character: "-")
            builder.line("Font A Normal")
            builder.bold(true)
            builder.line("Font A Bold")
            builder.bold(false)
            builder.underline(.single)
            builder.line("Font A Underline")
            builder.underline(.none)
            builder.font(.fontB)
            builder.line("Font B Compact Text Sample")
            builder.font(.fontA)

            builder.alignment(.left)
            builder.line("Left")
            builder.alignment(.center)
            builder.line("Center")
            builder.alignment(.right)
            builder.line("Right")

            builder.alignment(.left)
            builder.horizontalRule(character: "-")
            builder.alignment(.center)
            builder.feed(lines: 1)
            builder.qrCode("GLASSPRINT|\(settings.paperWidth.rawValue)|OK", moduleSize: 5, errorCorrection: .medium)
            builder.feed(lines: 1)
            builder.font(.fontB)
            builder.line("If this slip is crisp, printing works.")
            builder.font(.fontA)

            finalize(&builder, settings: settings)
        }
    }

    private static func configureHeader(_ builder: inout ESCPOSBuilder, settings: PrinterSettings) {
        builder.initialize()
        builder.codePage(settings.codePage)
        builder.defaultLineSpacing()
        builder.alignment(.left)
    }

    private static func finalize(_ builder: inout ESCPOSBuilder, settings: PrinterSettings) {
        if settings.extraFeedLinesBeforeCut > 0 {
            builder.feed(lines: settings.extraFeedLinesBeforeCut)
        }
        if settings.autoCut {
            builder.cut(mode: settings.cutMode)
        }
    }

    private static func appendOptionalQR(document: ReceiptTemplateDocument, builder: inout ESCPOSBuilder) {
        guard document.includeQRCode else { return }
        let payload = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return }
        builder.alignment(.center)
        builder.feed(lines: 1)
        builder.qrCode(payload, moduleSize: 6, errorCorrection: .medium)
        builder.feed(lines: 1)
    }

    private static func formatTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private static func framedBitmap(_ bitmap: MonochromeBitmap, thickness: Int) -> MonochromeBitmap {
        guard bitmap.width > 0, bitmap.height > 0, bitmap.bytesPerRow > 0 else {
            return bitmap
        }
        let requiredBytes = bitmap.bytesPerRow * bitmap.height
        var bytes = [UInt8](repeating: 0, count: requiredBytes)
        let copyCount = min(requiredBytes, bitmap.packedData.count)
        if copyCount > 0 {
            bitmap.packedData.copyBytes(to: &bytes, count: copyCount)
        }

        let border = max(1, min(thickness, min(bitmap.width, bitmap.height) / 2))

        for y in 0..<bitmap.height {
            let isHorizontalBorder = y < border || y >= bitmap.height - border
            let rowStart = y * bitmap.bytesPerRow
            if isHorizontalBorder {
                for x in 0..<bitmap.width {
                    bytes[rowStart + (x >> 3)] |= UInt8(1 << (7 - (x & 7)))
                }
            } else {
                for offset in 0..<border {
                    let leftX = offset
                    let rightX = bitmap.width - 1 - offset
                    bytes[rowStart + (leftX >> 3)] |= UInt8(1 << (7 - (leftX & 7)))
                    bytes[rowStart + (rightX >> 3)] |= UInt8(1 << (7 - (rightX & 7)))
                }
            }
        }

        return MonochromeBitmap(
            width: bitmap.width,
            height: bitmap.height,
            bytesPerRow: bitmap.bytesPerRow,
            packedData: Data(bytes)
        )
    }
}
