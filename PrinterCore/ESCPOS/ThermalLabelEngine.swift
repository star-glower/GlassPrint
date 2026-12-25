import Foundation

/// Supported printable thermal label layouts in GlassPrint Label Studio.
public enum ThermalLabelKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case storageBox
    case fridgeExpiry
    case nameBadge
    case tearOffTicket

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch self {
        case .storageBox:
            L10n.pick(en: "Storage Box", de: "Lagerbox", ru: "Коробка", language: language)
        case .fridgeExpiry:
            L10n.pick(en: "Fridge & Expiry", de: "Haltbarkeit", ru: "Срок годности", language: language)
        case .nameBadge:
            L10n.pick(en: "Name Badge", de: "Namensschild", ru: "Бейдж", language: language)
        case .tearOffTicket:
            L10n.pick(en: "Tear-Off Ticket", de: "Abriss-Ticket", ru: "Билет", language: language)
        }
    }

    public var systemImage: String {
        switch self {
        case .storageBox: "shippingbox"
        case .fridgeExpiry: "calendar.badge.clock"
        case .nameBadge: "person.text.rectangle"
        case .tearOffTicket: "ticket"
        }
    }
}

/// Storage environment badge printed on fridge and jar expiry labels.
public enum StorageCondition: String, CaseIterable, Identifiable, Codable, Sendable {
    case fridge
    case freezer
    case pantry

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch self {
        case .fridge:
            L10n.pick(en: "Fridge", de: "Kühlschrank", ru: "Холодильник", language: language)
        case .freezer:
            L10n.pick(en: "Freezer", de: "Tiefkühlfach", ru: "Морозильник", language: language)
        case .pantry:
            L10n.pick(en: "Pantry", de: "Vorratsschrank", ru: "Кладовая", language: language)
        }
    }
}

/// Editable document backing all four thermal label modes.
public struct ThermalLabelDocument: Codable, Equatable, Sendable {
    public static let ticketCountRange: ClosedRange<Int> = 1...20

    public var kind: ThermalLabelKind

    // Storage Box
    public var boxCode: String
    public var boxCategory: String
    public var boxItems: String
    public var isFragile: Bool
    public var isThisSideUp: Bool
    public var boxIncludeQR: Bool

    // Fridge / Jar Expiry
    public var itemName: String
    public var prepDate: Date
    public var shelfLifeDays: Int
    public var storageCondition: StorageCondition
    public var allergens: String

    // Event Name Badge
    public var badgeFullName: String
    public var badgeRole: String
    public var badgeOrg: String
    public var badgeHandle: String
    public var badgeQRPayload: String

    // Tear-Off Ticket
    public var ticketEventTitle: String
    public var ticketDateText: String
    public var ticketVenueOrSeat: String
    public var ticketSerialPrefix: String
    public var ticketSerialStart: Int
    public var ticketCount: Int
    public var ticketIncludeQR: Bool

    private enum CodingKeys: String, CodingKey {
        case kind
        case boxCode
        case boxCategory
        case boxItems
        case isFragile
        case isThisSideUp
        case boxIncludeQR
        case itemName
        case prepDate
        case shelfLifeDays
        case storageCondition
        case allergens
        case badgeFullName
        case badgeRole
        case badgeOrg
        case badgeHandle
        case badgeQRPayload
        case ticketEventTitle
        case ticketDateText
        case ticketVenueOrSeat
        case ticketSerialPrefix
        case ticketSerialStart
        case ticketCount
        case ticketIncludeQR
    }

    public init(
        kind: ThermalLabelKind = .storageBox,
        boxCode: String = "BOX-01",
        boxCategory: String = "Kitchen",
        boxItems: String = "Plates\nGlasses\nCoffee mugs",
        isFragile: Bool = true,
        isThisSideUp: Bool = true,
        boxIncludeQR: Bool = true,
        itemName: String = "Homemade Tomato Sauce",
        prepDate: Date = ThermalLabelEngine.defaultPrepDate(),
        shelfLifeDays: Int = 7,
        storageCondition: StorageCondition = .fridge,
        allergens: String = "",
        badgeFullName: String = "Alex Rivera",
        badgeRole: String = "Speaker",
        badgeOrg: String = "GlassPrint Conf",
        badgeHandle: String = "@alexrivera",
        badgeQRPayload: String = "https://glassprint.app",
        ticketEventTitle: String = "Friday Movie Night",
        ticketDateText: String = "Fri 20:00",
        ticketVenueOrSeat: String = "Room A - General Admission",
        ticketSerialPrefix: String = "GP-",
        ticketSerialStart: Int = 1,
        ticketCount: Int = 2,
        ticketIncludeQR: Bool = true
    ) {
        self.kind = kind
        self.boxCode = boxCode
        self.boxCategory = boxCategory
        self.boxItems = boxItems
        self.isFragile = isFragile
        self.isThisSideUp = isThisSideUp
        self.boxIncludeQR = boxIncludeQR
        self.itemName = itemName
        self.prepDate = prepDate
        self.shelfLifeDays = max(0, shelfLifeDays)
        self.storageCondition = storageCondition
        self.allergens = allergens
        self.badgeFullName = badgeFullName
        self.badgeRole = badgeRole
        self.badgeOrg = badgeOrg
        self.badgeHandle = badgeHandle
        self.badgeQRPayload = badgeQRPayload
        self.ticketEventTitle = ticketEventTitle
        self.ticketDateText = ticketDateText
        self.ticketVenueOrSeat = ticketVenueOrSeat
        self.ticketSerialPrefix = ticketSerialPrefix
        self.ticketSerialStart = ticketSerialStart
        self.ticketCount = Self.clampTicketCount(ticketCount)
        self.ticketIncludeQR = ticketIncludeQR
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = ThermalLabelDocument.defaultDocument(for: .english)

        self.kind = try container.decodeIfPresent(ThermalLabelKind.self, forKey: .kind) ?? fallback.kind
        self.boxCode = try container.decodeIfPresent(String.self, forKey: .boxCode) ?? fallback.boxCode
        self.boxCategory = try container.decodeIfPresent(String.self, forKey: .boxCategory) ?? fallback.boxCategory
        self.boxItems = try container.decodeIfPresent(String.self, forKey: .boxItems) ?? fallback.boxItems
        self.isFragile = try container.decodeIfPresent(Bool.self, forKey: .isFragile) ?? fallback.isFragile
        self.isThisSideUp = try container.decodeIfPresent(Bool.self, forKey: .isThisSideUp) ?? fallback.isThisSideUp
        self.boxIncludeQR = try container.decodeIfPresent(Bool.self, forKey: .boxIncludeQR) ?? fallback.boxIncludeQR
        self.itemName = try container.decodeIfPresent(String.self, forKey: .itemName) ?? fallback.itemName
        self.prepDate = try container.decodeIfPresent(Date.self, forKey: .prepDate) ?? fallback.prepDate
        let rawShelfLife = try container.decodeIfPresent(Int.self, forKey: .shelfLifeDays) ?? fallback.shelfLifeDays
        self.shelfLifeDays = max(0, rawShelfLife)
        self.storageCondition = try container.decodeIfPresent(StorageCondition.self, forKey: .storageCondition) ?? fallback.storageCondition
        self.allergens = try container.decodeIfPresent(String.self, forKey: .allergens) ?? fallback.allergens
        self.badgeFullName = try container.decodeIfPresent(String.self, forKey: .badgeFullName) ?? fallback.badgeFullName
        self.badgeRole = try container.decodeIfPresent(String.self, forKey: .badgeRole) ?? fallback.badgeRole
        self.badgeOrg = try container.decodeIfPresent(String.self, forKey: .badgeOrg) ?? fallback.badgeOrg
        self.badgeHandle = try container.decodeIfPresent(String.self, forKey: .badgeHandle) ?? fallback.badgeHandle
        self.badgeQRPayload = try container.decodeIfPresent(String.self, forKey: .badgeQRPayload) ?? fallback.badgeQRPayload
        self.ticketEventTitle = try container.decodeIfPresent(String.self, forKey: .ticketEventTitle) ?? fallback.ticketEventTitle
        self.ticketDateText = try container.decodeIfPresent(String.self, forKey: .ticketDateText) ?? fallback.ticketDateText
        self.ticketVenueOrSeat = try container.decodeIfPresent(String.self, forKey: .ticketVenueOrSeat) ?? fallback.ticketVenueOrSeat
        self.ticketSerialPrefix = try container.decodeIfPresent(String.self, forKey: .ticketSerialPrefix) ?? fallback.ticketSerialPrefix
        self.ticketSerialStart = try container.decodeIfPresent(Int.self, forKey: .ticketSerialStart) ?? fallback.ticketSerialStart
        let rawTicketCount = try container.decodeIfPresent(Int.self, forKey: .ticketCount) ?? fallback.ticketCount
        self.ticketCount = Self.clampTicketCount(rawTicketCount)
        self.ticketIncludeQR = try container.decodeIfPresent(Bool.self, forKey: .ticketIncludeQR) ?? fallback.ticketIncludeQR
    }

    public static func defaultDocument(for language: AppLanguage) -> ThermalLabelDocument {
        let prepDate = ThermalLabelEngine.defaultPrepDate()
        switch language {
        case .english:
            return ThermalLabelDocument(prepDate: prepDate)
        case .german:
            return ThermalLabelDocument(
                kind: .storageBox,
                boxCode: "BOX-01",
                boxCategory: "Küche",
                boxItems: "Teller\nGläser\nKaffeetassen",
                isFragile: true,
                isThisSideUp: true,
                boxIncludeQR: true,
                itemName: "Hausgemachte Tomatensoße",
                prepDate: prepDate,
                shelfLifeDays: 7,
                storageCondition: .fridge,
                allergens: "",
                badgeFullName: "Lukas Weber",
                badgeRole: "Referent",
                badgeOrg: "GlassPrint Konferenz",
                badgeHandle: "@lukasweber",
                badgeQRPayload: "https://glassprint.app",
                ticketEventTitle: "Filmabend",
                ticketDateText: "Fr 20:00",
                ticketVenueOrSeat: "Saal A - Freie Platzwahl",
                ticketSerialPrefix: "GP-",
                ticketSerialStart: 1,
                ticketCount: 2,
                ticketIncludeQR: true
            )
        case .russian:
            return ThermalLabelDocument(
                kind: .storageBox,
                boxCode: "КОР-01",
                boxCategory: "Кухня",
                boxItems: "Тарелки\nСтаканы\nКружки",
                isFragile: true,
                isThisSideUp: true,
                boxIncludeQR: true,
                itemName: "Домашний томатный соус",
                prepDate: prepDate,
                shelfLifeDays: 7,
                storageCondition: .fridge,
                allergens: "",
                badgeFullName: "Анна Соколова",
                badgeRole: "Спикер",
                badgeOrg: "Конференция GlassPrint",
                badgeHandle: "@annasokolova",
                badgeQRPayload: "https://glassprint.app",
                ticketEventTitle: "Киновечер",
                ticketDateText: "Пт 20:00",
                ticketVenueOrSeat: "Зал А - Свободная посадка",
                ticketSerialPrefix: "GP-",
                ticketSerialStart: 1,
                ticketCount: 2,
                ticketIncludeQR: true
            )
        }
    }

    static func clampTicketCount(_ value: Int) -> Int {
        min(max(value, ticketCountRange.lowerBound), ticketCountRange.upperBound)
    }
}

/// Pure-Foundation generator for storage box, expiry, event badge, and tear-off ticket thermal labels.
public enum ThermalLabelEngine {
    private static let maxBoxQRUTF8Bytes = 500
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let scissorCore = "- - - 8< - - -"

    private static let gregorianUTCCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        if let utc = TimeZone(secondsFromGMT: 0) {
            calendar.timeZone = utc
        }
        calendar.locale = posixLocale
        return calendar
    }()

    /// Returns a deterministic noon-UTC date representing today's local Gregorian calendar day.
    public static func defaultPrepDate(referenceDate: Date = Date()) -> Date {
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = .current
        localCalendar.locale = posixLocale

        let localComponents = localCalendar.dateComponents([.year, .month, .day], from: referenceDate)
        var utcComponents = DateComponents()
        utcComponents.calendar = gregorianUTCCalendar
        utcComponents.timeZone = gregorianUTCCalendar.timeZone
        utcComponents.year = localComponents.year ?? 2026
        utcComponents.month = localComponents.month ?? 1
        utcComponents.day = localComponents.day ?? 1
        utcComponents.hour = 12
        return gregorianUTCCalendar.date(from: utcComponents) ?? referenceDate
    }

    /// Computes the deterministic best-by date using Gregorian UTC calendar day arithmetic.
    /// Negative `shelfLifeDays` values are clamped to `0`.
    public static func bestByDate(from prepDate: Date, shelfLifeDays: Int) -> Date {
        let clampedDays = max(0, shelfLifeDays)
        guard clampedDays > 0 else { return prepDate }
        return gregorianUTCCalendar.date(byAdding: .day, value: clampedDays, to: prepDate) ?? prepDate
    }

    /// Formats a date using pure Gregorian calendar components (no per-call `DateFormatter` allocation).
    /// English uses `YYYY-MM-DD`; German and Russian use `DD.MM.YYYY`.
    public static func formatDate(_ date: Date, language: AppLanguage) -> String {
        let components = gregorianUTCCalendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 2026
        let month = components.month ?? 1
        let day = components.day ?? 1

        switch language {
        case .english:
            return String(format: "%04d-%02d-%02d", locale: posixLocale, year, month, day)
        case .german, .russian:
            return String(format: "%02d.%02d.%04d", locale: posixLocale, day, month, year)
        }
    }

    /// Produces wrapped monospace lines fitting `paperWidth.charactersPerLineFontA` for preview and testing.
    public static func previewLines(
        for document: ThermalLabelDocument,
        paperWidth: PaperWidth,
        language: AppLanguage
    ) -> [String] {
        let maxCols = paperWidth.charactersPerLineFontA

        switch document.kind {
        case .storageBox:
            return storageBoxPreviewLines(document: document, maxCols: maxCols, language: language)
        case .fridgeExpiry:
            return fridgeExpiryPreviewLines(document: document, maxCols: maxCols, language: language)
        case .nameBadge:
            return nameBadgePreviewLines(document: document, maxCols: maxCols, language: language)
        case .tearOffTicket:
            return tearOffTicketPreviewLines(document: document, maxCols: maxCols, language: language)
        }
    }

    /// Encodes `document` as an ESC/POS byte stream honoring `settings` and `includeTrailingCut`.
    public static func buildESCPOS(
        document: ThermalLabelDocument,
        settings: PrinterSettings,
        includeTrailingCut: Bool = true
    ) -> Data {
        let language = settings.appLanguage
        let maxCols = settings.paperWidth.charactersPerLineFontA

        return ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            builder.initialize()
            builder.codePage(settings.codePage)
            builder.defaultLineSpacing()
            builder.alignment(.left)

            switch document.kind {
            case .storageBox:
                renderStorageBox(&builder, document: document, paperWidth: settings.paperWidth, language: language)
            case .fridgeExpiry:
                renderFridgeExpiry(&builder, document: document, language: language)
            case .nameBadge:
                renderNameBadge(&builder, document: document, paperWidth: settings.paperWidth, language: language)
            case .tearOffTicket:
                renderTearOffTickets(&builder, document: document, paperWidth: settings.paperWidth, maxCols: maxCols, language: language)
            }

            if includeTrailingCut {
                if settings.extraFeedLinesBeforeCut > 0 {
                    builder.feed(lines: settings.extraFeedLinesBeforeCut)
                }
                if settings.autoCut {
                    builder.cut(mode: settings.cutMode)
                }
            }
        }
    }

    // MARK: - Preview Builders

    private static func storageBoxPreviewLines(
        document: ThermalLabelDocument,
        maxCols: Int,
        language: AppLanguage
    ) -> [String] {
        var lines: [String] = []
        let doubleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "=")
        let singleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "-")
        let code = resolvedBoxCode(document.boxCode, language: language)
        let category = trimmed(document.boxCategory)
        let items = normalizedItemLines(document.boxItems)

        lines.append(doubleRule)
        lines.append(contentsOf: wrappedCentered(code, maxCols: maxCols))
        if !category.isEmpty {
            let categoryLabel = L10n.pick(en: "Category", de: "Kategorie", ru: "Категория", language: language)
            lines.append(contentsOf: wrappedCentered("\(categoryLabel): \(category)", maxCols: maxCols))
        }
        lines.append(singleRule)

        if !items.isEmpty {
            for item in items {
                lines.append(contentsOf: TextLayoutEngine.wrap(item, maxColumns: maxCols))
            }
        }

        if document.isFragile {
            lines.append("")
            lines.append(contentsOf: wrappedCentered(fragileBanner(for: language), maxCols: maxCols))
        }
        if document.isThisSideUp {
            lines.append(contentsOf: wrappedCentered(thisSideUpBanner(for: language), maxCols: maxCols))
        }
        if document.boxIncludeQR, !boxQRPayload(from: document, resolvedCode: code, items: items).isEmpty {
            lines.append(contentsOf: wrappedCentered("[QR: \(code)]", maxCols: maxCols))
        }
        lines.append(doubleRule)
        return lines
    }

    private static func fridgeExpiryPreviewLines(
        document: ThermalLabelDocument,
        maxCols: Int,
        language: AppLanguage
    ) -> [String] {
        var lines: [String] = []
        let doubleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "=")
        let singleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "-")
        let itemName = resolvedItemName(document.itemName, language: language)
        let clampedDays = max(0, document.shelfLifeDays)
        let bestBy = bestByDate(from: document.prepDate, shelfLifeDays: clampedDays)
        let prepText = formatDate(document.prepDate, language: language)
        let bestByText = formatDate(bestBy, language: language)
        let allergens = trimmed(document.allergens)

        lines.append(doubleRule)
        lines.append(contentsOf: wrappedCentered(expiryHeader(for: language), maxCols: maxCols))
        lines.append(singleRule)
        lines.append(contentsOf: TextLayoutEngine.wrap(itemName, maxColumns: maxCols))
        lines.append(contentsOf: wrappedCentered(storageBadgeText(document.storageCondition, language: language), maxCols: maxCols))
        lines.append(singleRule)
        lines.append(TextLayoutEngine.formatColumns(left: prepLabel(for: language), right: prepText, totalColumns: maxCols))
        lines.append(TextLayoutEngine.formatColumns(left: bestByLabel(for: language), right: bestByText, totalColumns: maxCols))
        lines.append(TextLayoutEngine.formatColumns(left: shelfLifeLabel(for: language), right: formattedDays(clampedDays, language: language), totalColumns: maxCols))

        if !allergens.isEmpty {
            lines.append(singleRule)
            let prefix = allergensLabel(for: language)
            lines.append(contentsOf: TextLayoutEngine.wrap("! \(prefix): \(allergens)", maxColumns: maxCols))
        }
        lines.append(doubleRule)
        return lines
    }

    private static func nameBadgePreviewLines(
        document: ThermalLabelDocument,
        maxCols: Int,
        language: AppLanguage
    ) -> [String] {
        var lines: [String] = []
        let doubleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "=")
        let singleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "-")
        let fullName = resolvedBadgeName(document.badgeFullName, language: language)
        let role = trimmed(document.badgeRole)
        let org = trimmed(document.badgeOrg)
        let handle = trimmed(document.badgeHandle)
        let qrPayload = trimmed(document.badgeQRPayload)

        lines.append(doubleRule)
        lines.append(contentsOf: wrappedCentered(nameBadgeHeader(for: language), maxCols: maxCols))
        lines.append(singleRule)
        lines.append("")
        lines.append(contentsOf: wrappedCentered(fullName, maxCols: maxCols))
        if !role.isEmpty {
            lines.append(contentsOf: wrappedCentered(role, maxCols: maxCols))
        }
        if !org.isEmpty {
            lines.append(contentsOf: wrappedCentered(org, maxCols: maxCols))
        }
        if !handle.isEmpty {
            lines.append(contentsOf: wrappedCentered(handle, maxCols: maxCols))
        }
        if !qrPayload.isEmpty {
            lines.append("")
            lines.append(contentsOf: wrappedCentered("[QR]", maxCols: maxCols))
        }
        lines.append("")
        lines.append(doubleRule)
        return lines
    }

    private static func tearOffTicketPreviewLines(
        document: ThermalLabelDocument,
        maxCols: Int,
        language: AppLanguage
    ) -> [String] {
        var lines: [String] = []
        let doubleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "=")
        let singleRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "-")
        let cutLine = scissorDivider(columns: maxCols)
        let title = resolvedTicketTitle(document.ticketEventTitle, language: language)
        let dateText = trimmed(document.ticketDateText)
        let venue = trimmed(document.ticketVenueOrSeat)
        let count = ThermalLabelDocument.clampTicketCount(document.ticketCount)

        for index in 0..<count {
            let serial = formattedSerial(
                prefix: document.ticketSerialPrefix,
                start: document.ticketSerialStart,
                offset: index
            )

            lines.append(doubleRule)
            lines.append(contentsOf: wrappedCentered(title, maxCols: maxCols))
            lines.append(singleRule)

            if !dateText.isEmpty {
                lines.append(TextLayoutEngine.formatColumns(left: dateLabel(for: language), right: dateText, totalColumns: maxCols))
            }
            if !venue.isEmpty {
                lines.append(contentsOf: TextLayoutEngine.wrap("\(venueLabel(for: language)): \(venue)", maxColumns: maxCols))
            }
            lines.append(TextLayoutEngine.formatColumns(left: serialLabel(for: language), right: serial, totalColumns: maxCols))

            if document.ticketIncludeQR {
                lines.append(contentsOf: wrappedCentered("[QR: \(serial)]", maxCols: maxCols))
            }

            lines.append(cutLine)
            lines.append(TextLayoutEngine.formatColumns(left: stubLabel(for: language), right: serial, totalColumns: maxCols))
            lines.append(contentsOf: TextLayoutEngine.wrap(title, maxColumns: maxCols).prefix(1))
            if !dateText.isEmpty {
                lines.append(contentsOf: TextLayoutEngine.wrap(dateText, maxColumns: maxCols).prefix(1))
            }
            lines.append(doubleRule)

            if index < count - 1 {
                lines.append("")
                lines.append(cutLine)
                lines.append("")
            }
        }

        return lines
    }

    // MARK: - ESC/POS Renderers

    private static func renderStorageBox(
        _ builder: inout ESCPOSBuilder,
        document: ThermalLabelDocument,
        paperWidth: PaperWidth,
        language: AppLanguage
    ) {
        let code = resolvedBoxCode(document.boxCode, language: language)
        let category = trimmed(document.boxCategory)
        let items = normalizedItemLines(document.boxItems)

        builder.horizontalRule(character: "=")
        builder.alignment(.center)
        builder.bold(true)
        builder.textSize(width: .x2, height: .x2)
        builder.line(code)
        builder.textSize(width: .x1, height: .x1)
        if !category.isEmpty {
            let categoryLabel = L10n.pick(en: "Category", de: "Kategorie", ru: "Категория", language: language)
            builder.line("\(categoryLabel): \(category)")
        }
        builder.bold(false)
        builder.alignment(.left)
        builder.horizontalRule(character: "-")

        for item in items {
            builder.line(item)
        }

        if document.isFragile {
            builder.line()
            builder.alignment(.center)
            builder.bold(true)
            builder.inverse(true)
            builder.line(" \(fragileBanner(for: language)) ")
            builder.inverse(false)
            builder.bold(false)
        }

        if document.isThisSideUp {
            builder.alignment(.center)
            builder.bold(true)
            builder.line(thisSideUpBanner(for: language))
            builder.bold(false)
        }

        if document.boxIncludeQR {
            let qrPayload = boxQRPayload(from: document, resolvedCode: code, items: items)
            if !qrPayload.isEmpty {
                builder.line()
                builder.alignment(.center)
                builder.qrCode(
                    qrPayload,
                    moduleSize: paperWidth == .mm80 ? 6 : 5,
                    errorCorrection: .medium
                )
                builder.line()
            }
        }

        builder.alignment(.left)
        builder.horizontalRule(character: "=")
    }

    private static func renderFridgeExpiry(
        _ builder: inout ESCPOSBuilder,
        document: ThermalLabelDocument,
        language: AppLanguage
    ) {
        let itemName = resolvedItemName(document.itemName, language: language)
        let clampedDays = max(0, document.shelfLifeDays)
        let bestBy = bestByDate(from: document.prepDate, shelfLifeDays: clampedDays)
        let prepText = formatDate(document.prepDate, language: language)
        let bestByText = formatDate(bestBy, language: language)
        let allergens = trimmed(document.allergens)

        builder.horizontalRule(character: "=")
        builder.alignment(.center)
        builder.bold(true)
        builder.line(expiryHeader(for: language))
        builder.bold(false)
        builder.alignment(.left)
        builder.horizontalRule(character: "-")

        builder.bold(true)
        builder.textSize(width: .x1, height: .x2)
        builder.line(itemName)
        builder.textSize(width: .x1, height: .x1)
        builder.bold(false)

        builder.line()
        builder.alignment(.center)
        builder.bold(true)
        builder.inverse(true)
        builder.line(" \(storageBadgeText(document.storageCondition, language: language)) ")
        builder.inverse(false)
        builder.bold(false)
        builder.alignment(.left)
        builder.horizontalRule(character: "-")

        builder.columns(left: prepLabel(for: language), right: prepText)
        builder.bold(true)
        builder.textSize(width: .x1, height: .x2)
        builder.columns(left: bestByLabel(for: language), right: bestByText)
        builder.textSize(width: .x1, height: .x1)
        builder.bold(false)
        builder.columns(left: shelfLifeLabel(for: language), right: formattedDays(clampedDays, language: language))

        if !allergens.isEmpty {
            builder.horizontalRule(character: "-")
            builder.bold(true)
            builder.line("! \(allergensLabel(for: language)): \(allergens)")
            builder.bold(false)
        }

        builder.horizontalRule(character: "=")
    }

    private static func renderNameBadge(
        _ builder: inout ESCPOSBuilder,
        document: ThermalLabelDocument,
        paperWidth: PaperWidth,
        language: AppLanguage
    ) {
        let fullName = resolvedBadgeName(document.badgeFullName, language: language)
        let role = trimmed(document.badgeRole)
        let org = trimmed(document.badgeOrg)
        let handle = trimmed(document.badgeHandle)
        let qrPayload = trimmed(document.badgeQRPayload)

        builder.horizontalRule(character: "=")
        builder.alignment(.center)
        builder.bold(true)
        builder.line(nameBadgeHeader(for: language))
        builder.bold(false)
        builder.alignment(.left)
        builder.horizontalRule(character: "-")

        builder.line()
        builder.alignment(.center)
        builder.bold(true)
        builder.textSize(width: .x2, height: .x2)
        builder.line(fullName)
        builder.textSize(width: .x1, height: .x1)
        builder.bold(false)
        builder.line()

        if !role.isEmpty {
            builder.bold(true)
            builder.line(role)
            builder.bold(false)
        }
        if !org.isEmpty {
            builder.line(org)
        }
        if !handle.isEmpty {
            builder.line(handle)
        }
        if !qrPayload.isEmpty {
            builder.line()
            builder.qrCode(
                qrPayload,
                moduleSize: paperWidth == .mm80 ? 6 : 5,
                errorCorrection: .medium
            )
        }
        builder.line()
        builder.alignment(.left)
        builder.horizontalRule(character: "=")
    }

    private static func renderTearOffTickets(
        _ builder: inout ESCPOSBuilder,
        document: ThermalLabelDocument,
        paperWidth: PaperWidth,
        maxCols: Int,
        language: AppLanguage
    ) {
        let title = resolvedTicketTitle(document.ticketEventTitle, language: language)
        let dateText = trimmed(document.ticketDateText)
        let venue = trimmed(document.ticketVenueOrSeat)
        let count = ThermalLabelDocument.clampTicketCount(document.ticketCount)
        let cutLine = scissorDivider(columns: maxCols)

        for index in 0..<count {
            let serial = formattedSerial(
                prefix: document.ticketSerialPrefix,
                start: document.ticketSerialStart,
                offset: index
            )

            builder.horizontalRule(character: "=")
            builder.alignment(.center)
            builder.bold(true)
            builder.textSize(width: .x1, height: .x2)
            builder.line(title)
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)
            builder.alignment(.left)
            builder.horizontalRule(character: "-")

            if !dateText.isEmpty {
                builder.columns(left: dateLabel(for: language), right: dateText)
            }
            if !venue.isEmpty {
                builder.line("\(venueLabel(for: language)): \(venue)")
            }
            builder.bold(true)
            builder.columns(left: serialLabel(for: language), right: serial)
            builder.bold(false)

            if document.ticketIncludeQR {
                let qrPayload = ticketQRPayload(serial: serial, title: title, dateText: dateText)
                builder.line()
                builder.alignment(.center)
                builder.qrCode(
                    qrPayload,
                    moduleSize: paperWidth == .mm80 ? 5 : 4,
                    errorCorrection: .medium
                )
                builder.line()
            }

            builder.alignment(.center)
            builder.line(cutLine, wrap: false)
            builder.alignment(.left)

            builder.bold(true)
            builder.columns(left: stubLabel(for: language), right: serial)
            builder.bold(false)
            builder.line(title)
            if !dateText.isEmpty {
                builder.line(dateText)
            }
            builder.horizontalRule(character: "=")

            if index < count - 1 {
                builder.line()
                builder.alignment(.center)
                builder.line(cutLine, wrap: false)
                builder.alignment(.left)
                builder.line()
            }
        }
    }

    // MARK: - Formatting & Localization Helpers

    static func formattedSerial(prefix: String, start: Int, offset: Int) -> String {
        let (value, overflow) = start.addingReportingOverflow(offset)
        let resolved = overflow ? Int.max : value
        return String(format: "%@%03d", locale: posixLocale, prefix, resolved)
    }

    static func scissorDivider(columns: Int) -> String {
        let limit = max(1, columns)
        if limit <= scissorCore.count {
            return String(scissorCore.prefix(limit))
        }

        let remaining = limit - scissorCore.count
        let leftCount = remaining / 2
        let rightCount = remaining - leftCount

        let leftUnit = "- "
        let leftRaw = String(repeating: leftUnit, count: (leftCount / leftUnit.count) + 1)
        let leftPad = String(leftRaw.suffix(leftCount))

        let rightUnit = " -"
        let rightRaw = String(repeating: rightUnit, count: (rightCount / rightUnit.count) + 1)
        let rightPad = String(rightRaw.prefix(rightCount))

        return leftPad + scissorCore + rightPad
    }

    private static func normalizedItemLines(_ raw: String) -> [String] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        return normalized
            .components(separatedBy: "\n")
            .map(trimmed)
            .filter { !$0.isEmpty }
            .map { line in
                if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("[ ] ") || line.hasPrefix("[x] ") || line.hasPrefix("[X] ") {
                    return line
                }
                return "- \(line)"
            }
    }

    private static func boxQRPayload(from document: ThermalLabelDocument, resolvedCode: String, items: [String]) -> String {
        var parts: [String] = [resolvedCode]
        let category = trimmed(document.boxCategory)
        if !category.isEmpty {
            parts.append("[\(category)]")
        }
        if !items.isEmpty {
            parts.append(items.joined(separator: ", "))
        }
        return truncateUTF8(parts.joined(separator: "\n"), maxBytes: maxBoxQRUTF8Bytes)
    }

    private static func ticketQRPayload(serial: String, title: String, dateText: String) -> String {
        [serial, title, dateText]
            .filter { !$0.isEmpty }
            .joined(separator: " | ")
    }

    private static func truncateUTF8(_ text: String, maxBytes: Int) -> String {
        guard text.utf8.count > maxBytes else { return text }
        var result = ""
        var byteCount = 0
        for character in text {
            let charBytes = character.utf8.count
            if byteCount + charBytes > maxBytes {
                break
            }
            result.append(character)
            byteCount += charBytes
        }
        return result
    }

    private static func wrappedCentered(_ text: String, maxCols: Int) -> [String] {
        TextLayoutEngine.wrap(text, maxColumns: maxCols).map { line in
            let padding = max(0, (maxCols - line.count) / 2)
            return String(repeating: " ", count: padding) + line
        }
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func resolvedBoxCode(_ raw: String, language: AppLanguage) -> String {
        let value = trimmed(raw)
        return value.isEmpty ? L10n.pick(en: "BOX", de: "BOX", ru: "КОРОБКА", language: language) : value
    }

    private static func resolvedItemName(_ raw: String, language: AppLanguage) -> String {
        let value = trimmed(raw)
        return value.isEmpty ? L10n.pick(en: "Unnamed Item", de: "Ohne Namen", ru: "Без названия", language: language) : value
    }

    private static func resolvedBadgeName(_ raw: String, language: AppLanguage) -> String {
        let value = trimmed(raw)
        return value.isEmpty ? L10n.pick(en: "Guest", de: "Gast", ru: "Гость", language: language) : value
    }

    private static func resolvedTicketTitle(_ raw: String, language: AppLanguage) -> String {
        let value = trimmed(raw)
        return value.isEmpty ? L10n.pick(en: "Event Ticket", de: "Veranstaltung", ru: "Билет", language: language) : value
    }

    private static func fragileBanner(for language: AppLanguage) -> String {
        L10n.pick(
            en: "*** FRAGILE ***",
            de: "*** ZERBRECHLICH ***",
            ru: "*** ХРУПКОЕ ***",
            language: language
        )
    }

    private static func thisSideUpBanner(for language: AppLanguage) -> String {
        L10n.pick(
            en: "^^^ THIS SIDE UP ^^^",
            de: "^^^ DIESE SEITE OBEN ^^^",
            ru: "^^^ ВЕРХ ЗДЕСЬ ^^^",
            language: language
        )
    }

    private static func expiryHeader(for language: AppLanguage) -> String {
        L10n.pick(
            en: "EXPIRY LABEL",
            de: "HALTBARKEITSETIKETT",
            ru: "СРОК ХРАНЕНИЯ",
            language: language
        )
    }

    private static func storageBadgeText(_ condition: StorageCondition, language: AppLanguage) -> String {
        "[ \(condition.displayName(for: language).uppercased()) ]"
    }

    private static func prepLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "Prep", de: "Abgefüllt", ru: "Приготовлено", language: language)
    }

    private static func bestByLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "BEST BY", de: "MHD bis", ru: "ГОДЕН ДО", language: language)
    }

    private static func shelfLifeLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "Shelf life", de: "Haltbarkeit", ru: "Срок", language: language)
    }

    private static func allergensLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "ALLERGENS", de: "ALLERGENE", ru: "АЛЛЕРГЕНЫ", language: language)
    }

    private static func nameBadgeHeader(for language: AppLanguage) -> String {
        L10n.pick(en: "EVENT BADGE", de: "NAMENSSCHILD", ru: "БЕЙДЖ УЧАСТНИКА", language: language)
    }

    private static func dateLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "DATE", de: "DATUM", ru: "ДАТА", language: language)
    }

    private static func venueLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "VENUE", de: "ORT", ru: "МЕСТО", language: language)
    }

    private static func serialLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "NO.", de: "NR.", ru: "№", language: language)
    }

    private static func stubLabel(for language: AppLanguage) -> String {
        L10n.pick(en: "STUB", de: "ABRISS", ru: "КОРЕШОК", language: language)
    }

    private static func formattedDays(_ days: Int, language: AppLanguage) -> String {
        switch language {
        case .english:
            return days == 1 ? "1 day" : "\(days) days"
        case .german:
            return days == 1 ? "1 Tag" : "\(days) Tage"
        case .russian:
            let mod100 = days % 100
            let mod10 = days % 10
            if (11...14).contains(mod100) {
                return "\(days) дней"
            }
            switch mod10 {
            case 1: return "\(days) день"
            case 2, 3, 4: return "\(days) дня"
            default: return "\(days) дней"
            }
        }
    }
}
