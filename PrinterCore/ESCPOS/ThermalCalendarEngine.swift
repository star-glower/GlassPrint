import Foundation

/// Playful utility printouts available in the Calendar & Fun studio mode.
public enum CalendarFunKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case monthCalendar
    case weeklyPlanner
    case billSplitter
    case fortuneSlip

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch self {
        case .monthCalendar:
            L10n.pick(en: "Month Calendar", de: "Monatskalender", ru: "Календарь", language: language)
        case .weeklyPlanner:
            L10n.pick(en: "Weekly Planner", de: "Wochenplaner", ru: "План недели", language: language)
        case .billSplitter:
            L10n.pick(en: "Bill Splitter", de: "Rechnung teilen", ru: "Разделить счёт", language: language)
        case .fortuneSlip:
            L10n.pick(en: "Fortune Slip", de: "Glückskeks", ru: "Предсказание", language: language)
        }
    }

    public var systemImage: String {
        switch self {
        case .monthCalendar: "calendar"
        case .weeklyPlanner: "list.bullet.rectangle"
        case .billSplitter: "dollarsign.circle"
        case .fortuneSlip: "sparkles"
        }
    }
}

/// Inputs for computing and printing a thermal bill-split receipt.
public struct BillSplitInput: Equatable, Codable, Sendable {
    public var title: String
    public var subtotal: Double
    public var tipPercent: Double
    public var peopleCount: Int
    public var pickedPayerName: String
    public var participantNames: [String]

    public init(
        title: String = "Dinner Split",
        subtotal: Double = 84.50,
        tipPercent: Double = 18.0,
        peopleCount: Int = 4,
        pickedPayerName: String = "",
        participantNames: [String] = ["Alex", "Sam", "Jordan", "Taylor"]
    ) {
        self.title = title
        self.subtotal = subtotal
        self.tipPercent = tipPercent
        self.peopleCount = peopleCount
        self.pickedPayerName = pickedPayerName
        self.participantNames = participantNames
    }

    /// Returns a culturally natural sample bill-split configuration for `language`.
    public static func defaultInput(for language: AppLanguage) -> BillSplitInput {
        switch language {
        case .english:
            BillSplitInput()
        case .german:
            BillSplitInput(
                title: "Abendessen",
                subtotal: 84.50,
                tipPercent: 10.0,
                peopleCount: 4,
                pickedPayerName: "",
                participantNames: ["Lukas", "Mia", "Jonas", "Lena"]
            )
        case .russian:
            BillSplitInput(
                title: "Счёт за ужин",
                subtotal: 3200.0,
                tipPercent: 10.0,
                peopleCount: 4,
                pickedPayerName: "",
                participantNames: ["Аня", "Максим", "Оля", "Дима"]
            )
        }
    }
}

/// Calculated totals for a bill split.
public struct BillSplitBreakdown: Equatable, Sendable {
    public let subtotal: Double
    public let tipAmount: Double
    public let total: Double
    public let perPerson: Double

    public init(subtotal: Double, tipAmount: Double, total: Double, perPerson: Double) {
        self.subtotal = subtotal
        self.tipAmount = tipAmount
        self.total = total
        self.perPerson = perPerson
    }
}

/// A fortune-cookie style slip ready for preview or thermal printing.
public struct FortuneSlip: Equatable, Sendable {
    public let quote: String
    public let author: String
    public let luckyNumbers: [Int]
    public let mood: String

    public init(quote: String, author: String, luckyNumbers: [Int], mood: String) {
        self.quote = quote
        self.author = author
        self.luckyNumbers = luckyNumbers
        self.mood = mood
    }
}

/// Pure Foundation generator for monospace calendars, weekly planners,
/// bill-split receipts, and deterministic fortune slips in English, German, and Russian.
public enum ThermalCalendarEngine {
    // MARK: - Text Line Generators

    /// Builds monospace calendar lines strictly fitting `paperWidth.charactersPerLineFontA`
    /// (35 columns on 58mm, 48 columns on 80mm). Uses the proleptic Gregorian calendar.
    /// Weeks start on Sunday for English and on Monday for German and Russian.
    public static func calendarLines(
        year: Int,
        month: Int,
        highlightDay: Int?,
        paperWidth: PaperWidth,
        language: AppLanguage = .english
    ) -> [String] {
        let maxCols = paperWidth.charactersPerLineFontA
        let clampedYear = max(1, min(9999, year))
        let clampedMonth = max(1, min(12, month))

        let calendar = gregorianUTCCalendar
        var components = DateComponents()
        components.year = clampedYear
        components.month = clampedMonth
        components.day = 1
        components.hour = 12

        guard
            let firstDay = calendar.date(from: components),
            let dayRange = calendar.range(of: .day, in: .month, for: firstDay)
        else {
            let invalid = L10n.pick(
                en: "INVALID DATE",
                de: "UNGÜLTIGES DATUM",
                ru: "НЕВЕРНАЯ ДАТА",
                language: language
            )
            return [centerLine(invalid, width: maxCols)]
        }

        let daysInMonth = dayRange.count
        let weekday = calendar.component(.weekday, from: firstDay) // 1 = Sun ... 7 = Sat
        let startsOnMonday = (language != .english)
        let firstWeekdayOffset = startsOnMonday ? ((weekday + 5) % 7) : (weekday - 1)

        let monthTitle = "\(monthNames(for: language)[clampedMonth - 1]) \(clampedYear)"
        let validHighlight: Int?
        if let highlightDay, (1...daysInMonth).contains(highlightDay) {
            validHighlight = highlightDay
        } else {
            validHighlight = nil
        }

        var lines: [String] = []
        lines.append(centerLine(monthTitle, width: maxCols))
        lines.append(TextLayoutEngine.horizontalRule(columns: maxCols, character: "="))

        let leftMargin: String
        let cellWidth: Int
        let dayHeaders: [String]
        if maxCols >= 48 {
            leftMargin = "   "
            cellWidth = 6
            dayHeaders = wideCalendarHeaders(for: language)
        } else {
            leftMargin = ""
            cellWidth = 5
            dayHeaders = compactCalendarHeaders(for: language)
        }

        let headerLine = trimTrailingSpaces(leftMargin + dayHeaders.joined())
        lines.append(clampLine(headerLine, maxColumns: maxCols))
        lines.append(TextLayoutEngine.horizontalRule(columns: maxCols, character: "-"))

        var row = leftMargin + String(repeating: " ", count: firstWeekdayOffset * cellWidth)
        var column = firstWeekdayOffset

        for day in 1...daysInMonth {
            let isHighlighted = (validHighlight == day)
            row.append(formatCalendarCell(day: day, highlighted: isHighlighted, cellWidth: cellWidth))
            column += 1

            if column == 7 {
                lines.append(clampLine(trimTrailingSpaces(row), maxColumns: maxCols))
                row = leftMargin
                column = 0
            }
        }

        if column > 0 {
            lines.append(clampLine(trimTrailingSpaces(row), maxColumns: maxCols))
        }

        lines.append(TextLayoutEngine.horizontalRule(columns: maxCols, character: "-"))
        if let highlighted = validHighlight {
            let legend = L10n.pick(
                en: "[\(highlighted)] = Marked Day",
                de: "[\(highlighted)] = Markiert",
                ru: "[\(highlighted)] = Отмечено",
                language: language
            )
            lines.append(clampLine(legend, maxColumns: maxCols))
        }

        return lines
    }

    /// Builds a Mon-Sun checklist planner with pen-writing space, fitting strictly within
    /// `paperWidth.charactersPerLineFontA`.
    public static func weeklyPlannerLines(
        weekTitle: String,
        paperWidth: PaperWidth,
        language: AppLanguage = .english
    ) -> [String] {
        let maxCols = paperWidth.charactersPerLineFontA
        let trimmed = weekTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmed.isEmpty ? defaultWeeklyTitle(for: language) : trimmed

        var lines: [String] = []
        let wrappedTitle = TextLayoutEngine.wrap(resolvedTitle, maxColumns: maxCols)
        for titleLine in wrappedTitle {
            lines.append(centerLine(titleLine, width: maxCols))
        }
        lines.append(TextLayoutEngine.horizontalRule(columns: maxCols, character: "="))
        lines.append(contentsOf: weeklyPlannerChecklistLines(paperWidth: paperWidth, language: language))
        return lines
    }

    // MARK: - Calculations & Fortunes

    /// Computes tip, total, and per-person share while clamping `peopleCount >= 1`,
    /// `subtotal >= 0`, and `tipPercent >= 0`.
    public static func computeBillSplit(_ input: BillSplitInput) -> BillSplitBreakdown {
        let safeSubtotal = input.subtotal.isFinite ? max(0, input.subtotal) : 0
        let safeTipPercent = input.tipPercent.isFinite ? max(0, input.tipPercent) : 0
        let safePeople = max(1, input.peopleCount)

        let tipAmount = safeSubtotal * (safeTipPercent / 100.0)
        let total = safeSubtotal + tipAmount
        let perPerson = total / Double(safePeople)

        return BillSplitBreakdown(
            subtotal: safeSubtotal,
            tipAmount: tipAmount,
            total: total,
            perPerson: perPerson
        )
    }

    /// Picks a localized fortune quote deterministically via SplitMix64 along with 6 unique
    /// sorted lucky numbers in `1...59`.
    public static func randomFortune(
        seed: UInt64 = UInt64.random(in: 1...UInt64.max),
        language: AppLanguage = .english
    ) -> FortuneSlip {
        let bank = fortuneBank(for: language)
        var rng = SplitMix64(seed: seed)
        let entryIndex = Int.random(in: 0..<bank.count, using: &rng)
        let entry = bank[entryIndex]

        var numbers: Set<Int> = []
        numbers.reserveCapacity(6)
        while numbers.count < 6 {
            numbers.insert(Int.random(in: 1...59, using: &rng))
        }

        return FortuneSlip(
            quote: entry.quote,
            author: entry.author,
            luckyNumbers: numbers.sorted(),
            mood: entry.mood
        )
    }

    // MARK: - ESC/POS Builders

    /// Builds an ESC/POS byte stream for a monthly calendar slip with optional handwritten notes lines.
    public static func buildMonthCalendarESCPOS(
        year: Int,
        month: Int,
        highlightDay: Int?,
        title: String,
        notesPrompt: Bool,
        settings: PrinterSettings
    ) -> Data {
        let language = settings.appLanguage
        let maxCols = settings.paperWidth.charactersPerLineFontA
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        return ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)

            if !trimmedTitle.isEmpty {
                builder.alignment(.center)
                builder.bold(true)
                builder.textSize(width: .x1, height: .x2)
                builder.line(trimmedTitle)
                builder.textSize(width: .x1, height: .x1)
                builder.bold(false)
            }

            builder.alignment(.left)
            let rows = calendarLines(
                year: year,
                month: month,
                highlightDay: highlightDay,
                paperWidth: settings.paperWidth,
                language: language
            )
            for row in rows {
                builder.line(row, wrap: false)
            }

            if notesPrompt {
                builder.feed(lines: 1)
                builder.bold(true)
                builder.line(
                    L10n.pick(en: "NOTES:", de: "NOTIZEN:", ru: "ЗАМЕТКИ:", language: language),
                    wrap: false
                )
                builder.bold(false)
                let blankRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "_")
                for _ in 0..<3 {
                    builder.feed(lines: 1)
                    builder.line(blankRule, wrap: false)
                }
            }

            finalize(&builder, settings: settings)
        }
    }

    /// Builds an ESC/POS byte stream for a tear-off Mon-Sun checklist planner.
    public static func buildWeeklyPlannerESCPOS(
        weekTitle: String,
        settings: PrinterSettings
    ) -> Data {
        let language = settings.appLanguage
        let maxCols = settings.paperWidth.charactersPerLineFontA
        let trimmedTitle = weekTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmedTitle.isEmpty ? defaultWeeklyTitle(for: language) : trimmedTitle

        return ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)

            builder.alignment(.center)
            builder.bold(true)
            builder.textSize(width: .x1, height: .x2)
            builder.line(resolvedTitle)
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)

            builder.alignment(.left)
            builder.horizontalRule(character: "=")

            let rows = weeklyPlannerChecklistLines(paperWidth: settings.paperWidth, language: language)
            for row in rows {
                builder.line(row, wrap: false)
            }

            builder.feed(lines: 1)
            builder.bold(true)
            builder.line(
                L10n.pick(en: "WEEK GOAL:", de: "WOCHENZIEL:", ru: "ЦЕЛЬ НЕДЕЛИ:", language: language),
                wrap: false
            )
            builder.bold(false)
            let blankRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "_")
            builder.feed(lines: 1)
            builder.line(blankRule, wrap: false)
            builder.feed(lines: 1)
            builder.alignment(.center)
            builder.font(.fontB)
            builder.line(
                L10n.pick(
                    en: "One small win each day.",
                    de: "Ein kleiner Erfolg jeden Tag.",
                    ru: "По маленькой победе каждый день.",
                    language: language
                )
            )
            builder.font(.fontA)

            finalize(&builder, settings: settings)
        }
    }

    /// Builds an ESC/POS byte stream for a bill-split receipt with optional card-roulette payer callout.
    public static func buildBillSplitESCPOS(
        input: BillSplitInput,
        settings: PrinterSettings,
        now: Date = Date()
    ) -> Data {
        let language = settings.appLanguage
        let breakdown = computeBillSplit(input)
        let safeTipPercent = input.tipPercent.isFinite ? max(0, input.tipPercent) : 0
        let safePeople = max(1, input.peopleCount)
        let trimmedTitle = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmedTitle.isEmpty
            ? L10n.pick(en: "BILL SPLIT", de: "RECHNUNG TEILEN", ru: "РАЗДЕЛИТЬ СЧЁТ", language: language)
            : trimmedTitle
        let cleanParticipants = input.participantNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let trimmedPayer = input.pickedPayerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let upperPayer = trimmedPayer.uppercased(with: Locale(identifier: language.localeIdentifier))

        let tipLabel = L10n.pick(
            en: "Tip (\(formatPercent(safeTipPercent))%)",
            de: "Trinkgeld (\(formatPercent(safeTipPercent))%)",
            ru: "Чаевые (\(formatPercent(safeTipPercent))%)",
            language: language
        )

        return ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)

            builder.alignment(.center)
            builder.bold(true)
            builder.textSize(width: .x1, height: .x2)
            builder.line(resolvedTitle)
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)
            builder.font(.fontB)
            builder.line(formatTimestamp(now))
            builder.font(.fontA)

            builder.alignment(.left)
            builder.horizontalRule(character: "=")

            builder.columns(
                left: L10n.pick(en: "Subtotal", de: "Zwischensumme", ru: "Подытог", language: language),
                right: formatCurrency(breakdown.subtotal, language: language)
            )
            builder.columns(
                left: tipLabel,
                right: formatCurrency(breakdown.tipAmount, language: language)
            )
            builder.horizontalRule(character: "-")
            builder.bold(true)
            builder.columns(
                left: L10n.pick(en: "TOTAL", de: "GESAMT", ru: "ИТОГО", language: language),
                right: formatCurrency(breakdown.total, language: language)
            )
            builder.bold(false)
            builder.columns(
                left: L10n.pick(en: "People", de: "Personen", ru: "Человек", language: language),
                right: "\(safePeople)"
            )
            builder.bold(true)
            builder.columns(
                left: L10n.pick(en: "EACH PAYS", de: "PRO PERSON", ru: "С КАЖДОГО", language: language),
                right: formatCurrency(breakdown.perPerson, language: language)
            )
            builder.bold(false)

            builder.horizontalRule(character: "=")

            if !cleanParticipants.isEmpty {
                builder.line(
                    L10n.pick(en: "SPLIT BETWEEN:", de: "AUFGETEILT AUF:", ru: "УЧАСТНИКИ:", language: language)
                )
                builder.line(cleanParticipants.joined(separator: ", "))
            }

            if !trimmedPayer.isEmpty {
                builder.horizontalRule(character: "-")
                builder.alignment(.center)
                builder.bold(true)
                builder.line(
                    L10n.pick(en: "PAYER PICKED", de: "ES ZAHLT", ru: "ПЛАТИТ", language: language)
                )
                builder.inverse(true)
                builder.line(" \(upperPayer) ")
                builder.inverse(false)
                builder.bold(false)
            }

            builder.feed(lines: 1)
            builder.alignment(.center)
            builder.font(.fontB)
            builder.line(
                L10n.pick(
                    en: "Split fairly. Tip kindly.",
                    de: "Fair teilen, freundlich bleiben.",
                    ru: "Делим честно, оставляем с улыбкой.",
                    language: language
                )
            )
            builder.font(.fontA)

            finalize(&builder, settings: settings)
        }
    }

    /// Builds an ESC/POS byte stream for a pocket-sized fortune slip.
    public static func buildFortuneESCPOS(
        fortune: FortuneSlip,
        settings: PrinterSettings,
        now: Date = Date()
    ) -> Data {
        let language = settings.appLanguage
        let maxCols = settings.paperWidth.charactersPerLineFontA
        let quoteText = fortune.quote.trimmingCharacters(in: .whitespacesAndNewlines)
        let authorText = fortune.author.trimmingCharacters(in: .whitespacesAndNewlines)
        let moodText = fortune.mood.trimmingCharacters(in: .whitespacesAndNewlines)
        let numbersText = fortune.luckyNumbers
            .map { String(format: "%02d", locale: posixLocale, $0) }
            .joined(separator: "  ")

        return ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)

            builder.alignment(.center)
            builder.line(starBanner(columns: maxCols), wrap: false)
            builder.bold(true)
            builder.textSize(width: .x1, height: .x2)
            builder.line(
                L10n.pick(en: "FORTUNE SLIP", de: "GLÜCKSZETTEL", ru: "ПРЕДСКАЗАНИЕ", language: language)
            )
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)
            builder.line(starBanner(columns: maxCols), wrap: false)

            builder.feed(lines: 1)
            if !quoteText.isEmpty {
                let wrapped = TextLayoutEngine.wrap("\"\(quoteText)\"", maxColumns: max(8, maxCols - 2))
                for line in wrapped {
                    builder.line(line, wrap: false)
                }
            }
            if !authorText.isEmpty {
                builder.feed(lines: 1)
                builder.line("-- \(authorText)")
            }

            builder.feed(lines: 1)
            builder.alignment(.left)
            builder.horizontalRule(character: "-")
            if !moodText.isEmpty {
                builder.columns(
                    left: L10n.pick(en: "Mood", de: "Stimmung", ru: "Настрой", language: language),
                    right: moodText
                )
            }

            if !fortune.luckyNumbers.isEmpty {
                builder.alignment(.center)
                builder.font(.fontB)
                builder.line(
                    L10n.pick(
                        en: "LUCKY NUMBERS",
                        de: "GLÜCKSZAHLEN",
                        ru: "СЧАСТЛИВЫЕ ЧИСЛА",
                        language: language
                    )
                )
                builder.font(.fontA)
                builder.bold(true)
                builder.line(numbersText)
                builder.bold(false)
            }

            builder.alignment(.left)
            builder.horizontalRule(character: "-")
            builder.alignment(.center)
            builder.font(.fontB)
            builder.line(formatTimestamp(now))
            builder.line(
                L10n.pick(
                    en: "Tear, fold, keep in pocket.",
                    de: "Abreißen, falten, einstecken.",
                    ru: "Оторви, сложи, сохрани.",
                    language: language
                )
            )
            builder.font(.fontA)

            finalize(&builder, settings: settings)
        }
    }

    // MARK: - Private Localized Labels

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static let gregorianUTCCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private static let monthNamesEN = [
        "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
        "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"
    ]

    private static let monthNamesDE = [
        "JANUAR", "FEBRUAR", "MÄRZ", "APRIL", "MAI", "JUNI",
        "JULI", "AUGUST", "SEPTEMBER", "OKTOBER", "NOVEMBER", "DEZEMBER"
    ]

    private static let monthNamesRU = [
        "ЯНВАРЬ", "ФЕВРАЛЬ", "МАРТ", "АПРЕЛЬ", "МАЙ", "ИЮНЬ",
        "ИЮЛЬ", "АВГУСТ", "СЕНТЯБРЬ", "ОКТЯБРЬ", "НОЯБРЬ", "ДЕКАБРЬ"
    ]

    private static func monthNames(for language: AppLanguage) -> [String] {
        switch language {
        case .english: monthNamesEN
        case .german: monthNamesDE
        case .russian: monthNamesRU
        }
    }

    private static func wideCalendarHeaders(for language: AppLanguage) -> [String] {
        switch language {
        case .english:
            [" Sun  ", " Mon  ", " Tue  ", " Wed  ", " Thu  ", " Fri  ", " Sat  "]
        case .german:
            ["  Mo  ", "  Di  ", "  Mi  ", "  Do  ", "  Fr  ", "  Sa  ", "  So  "]
        case .russian:
            ["  Пн  ", "  Вт  ", "  Ср  ", "  Чт  ", "  Пт  ", "  Сб  ", "  Вс  "]
        }
    }

    private static func compactCalendarHeaders(for language: AppLanguage) -> [String] {
        switch language {
        case .english:
            [" Su  ", " Mo  ", " Tu  ", " We  ", " Th  ", " Fr  ", " Sa  "]
        case .german:
            [" Mo  ", " Di  ", " Mi  ", " Do  ", " Fr  ", " Sa  ", " So  "]
        case .russian:
            [" Пн  ", " Вт  ", " Ср  ", " Чт  ", " Пт  ", " Сб  ", " Вс  "]
        }
    }

    private static func defaultWeeklyTitle(for language: AppLanguage) -> String {
        L10n.pick(en: "WEEKLY PLANNER", de: "WOCHENPLANER", ru: "ПЛАН НЕДЕЛИ", language: language)
    }

    private static func weeklyLabels(for language: AppLanguage) -> [String] {
        switch language {
        case .english:
            ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        case .german:
            ["MO", "DI", "MI", "DO", "FR", "SA", "SO"]
        case .russian:
            ["ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ", "ВС"]
        }
    }

    // MARK: - Private Layout & Formatting Helpers

    private static func weeklyPlannerChecklistLines(
        paperWidth: PaperWidth,
        language: AppLanguage
    ) -> [String] {
        let maxCols = paperWidth.charactersPerLineFontA
        let labels = weeklyLabels(for: language)
        let prefixWidth = (labels.first?.count ?? 3) + 5 // "<DAY> [ ] "
        let indent = String(repeating: " ", count: (labels.first?.count ?? 3) + 1)
        let lineFillCount = max(1, maxCols - prefixWidth)
        let writeLine = String(repeating: "_", count: lineFillCount)
        let divider = TextLayoutEngine.horizontalRule(columns: maxCols, character: "-")

        var lines: [String] = []
        lines.reserveCapacity(labels.count * 3 - 1)
        for (index, day) in labels.enumerated() {
            lines.append(clampLine("\(day) [ ] \(writeLine)", maxColumns: maxCols))
            lines.append(clampLine("\(indent)[ ] \(writeLine)", maxColumns: maxCols))
            if index < labels.count - 1 {
                lines.append(divider)
            }
        }
        return lines
    }

    private static func formatCalendarCell(day: Int, highlighted: Bool, cellWidth: Int) -> String {
        if cellWidth >= 6 {
            if highlighted {
                return day < 10 ? "  [\(day)] " : " [\(day)] "
            }
            return day < 10 ? "   \(day)  " : "  \(day)  "
        }

        // 5-column cell for 58mm paper (7 * 5 = 35 cols).
        if highlighted {
            return day < 10 ? " [\(day)] " : "[\(day)] "
        }
        return day < 10 ? "  \(day)  " : " \(day)  "
    }

    private static func centerLine(_ text: String, width: Int) -> String {
        let clamped = clampLine(text, maxColumns: width)
        let padding = max(0, (width - clamped.count) / 2)
        return String(repeating: " ", count: padding) + clamped
    }

    private static func clampLine(_ text: String, maxColumns: Int) -> String {
        guard maxColumns > 0 else { return "" }
        if text.count <= maxColumns {
            return text
        }
        return String(text.prefix(maxColumns))
    }

    private static func trimTrailingSpaces(_ text: String) -> String {
        var end = text.endIndex
        while end > text.startIndex {
            let prev = text.index(before: end)
            if text[prev] == " " {
                end = prev
            } else {
                break
            }
        }
        return String(text[..<end])
    }

    private static func starBanner(columns: Int) -> String {
        guard columns > 0 else { return "" }
        let pattern = "* - "
        let repeats = (columns / pattern.count) + 1
        return String(String(repeating: pattern, count: repeats).prefix(columns))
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

    private static func formatCurrency(_ value: Double, language: AppLanguage) -> String {
        switch language {
        case .english:
            String(format: "$%.2f", locale: posixLocale, value)
        case .german:
            String(format: "%.2f", locale: posixLocale, value)
                .replacingOccurrences(of: ".", with: ",") + " €"
        case .russian:
            String(format: "%.2f", locale: posixLocale, value)
                .replacingOccurrences(of: ".", with: ",") + " руб."
        }
    }

    private static func formatPercent(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.005 {
            return String(format: "%.0f", locale: posixLocale, value.rounded())
        }
        return String(format: "%.1f", locale: posixLocale, value)
    }

    private static func formatTimestamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = posixLocale
        calendar.timeZone = .current
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%04d-%02d-%02d %02d:%02d",
            locale: posixLocale,
            components.year ?? 2026,
            components.month ?? 1,
            components.day ?? 1,
            components.hour ?? 0,
            components.minute ?? 0
        )
    }

    // MARK: - Deterministic PRNG

    private struct SplitMix64: RandomNumberGenerator {
        private var state: UInt64

        init(seed: UInt64) {
            self.state = seed
        }

        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    // MARK: - Curated Fortune Banks (28 Entries Each)

    private struct FortuneEntry: Sendable {
        let quote: String
        let author: String
        let mood: String
    }

    private static func fortuneBank(for language: AppLanguage) -> [FortuneEntry] {
        switch language {
        case .english: fortuneBankEN
        case .german: fortuneBankDE
        case .russian: fortuneBankRU
        }
    }

    private static let fortuneBankEN: [FortuneEntry] = [
        FortuneEntry(quote: "A small paper list beats a loud digital tab every single time.", author: "Receipt Desk", mood: "Focused"),
        FortuneEntry(quote: "Your next clean commit will arrive right after a real break.", author: "GlassPrint Oracle", mood: "Clear"),
        FortuneEntry(quote: "Today rewards whoever starts the awkward task before lunch.", author: "Morning Slip", mood: "Bold"),
        FortuneEntry(quote: "Good ideas travel fast; great coffee helps them land.", author: "Cafe Margin", mood: "Warm"),
        FortuneEntry(quote: "Something you forgot you built will solve a problem this week.", author: "Archive Note", mood: "Curious"),
        FortuneEntry(quote: "Cross off one tiny chore and watch the whole afternoon tilt lighter.", author: "Desk Alchemist", mood: "Steady"),
        FortuneEntry(quote: "The shortcut you skipped yesterday is the bug you avoided today.", author: "Quiet Craft", mood: "Sharp"),
        FortuneEntry(quote: "An unexpected compliment will follow a message you keep concise.", author: "Ink & Heat", mood: "Bright"),
        FortuneEntry(quote: "Do not chase perfection on a draft meant to be torn off.", author: "Roll Keeper", mood: "Light"),
        FortuneEntry(quote: "Your patience with a slow process pays double before Friday.", author: "Long Horizon", mood: "Calm"),
        FortuneEntry(quote: "Close three browser tabs and claim your bonus clarity.", author: "Analog Hint", mood: "Crisp"),
        FortuneEntry(quote: "A shared meal turns a minor detour into the week's highlight.", author: "Table Four", mood: "Generous"),
        FortuneEntry(quote: "Write it down on paper and your brain stops charging rent for it.", author: "Thermal Muse", mood: "Rested"),
        FortuneEntry(quote: "Bold typography covers small doubts; kind words cover big ones.", author: "Line Feed", mood: "Kind"),
        FortuneEntry(quote: "Look twice at the quiet corner of the room for the best clue.", author: "Margin Notes", mood: "Alert"),
        FortuneEntry(quote: "You are one sketch away from explaining what paragraphs could not.", author: "Dotted Grid", mood: "Creative"),
        FortuneEntry(quote: "The answer is already in your pocket, folded twice.", author: "Slip #42", mood: "Lucky"),
        FortuneEntry(quote: "Momentum prefers clumsy action over spotless hesitation.", author: "Paper Cut", mood: "Driven"),
        FortuneEntry(quote: "Say yes to the walk; the best phrasing waits outside.", author: "Afternoon Wind", mood: "Open"),
        FortuneEntry(quote: "A clean desk is nice, yet a finished slip is better.", author: "Workshop Rule", mood: "Grounded"),
        FortuneEntry(quote: "Keep the promise you made to your future self at 9 AM.", author: "Daybreak", mood: "Resolved"),
        FortuneEntry(quote: "Someone nearby appreciates the detail you thought went unnoticed.", author: "Small Signal", mood: "Grateful"),
        FortuneEntry(quote: "Refactor the plan, not just the words around it.", author: "Blueprint Slip", mood: "Clever"),
        FortuneEntry(quote: "Tonight favors leftovers, laughter, and turning notifications off.", author: "Evening Cut", mood: "Cozy"),
        FortuneEntry(quote: "Ask the simple question early and save everyone an hour.", author: "Second Draft", mood: "Direct"),
        FortuneEntry(quote: "Your streak starts with one check box marked honestly.", author: "Habit Press", mood: "Hopeful"),
        FortuneEntry(quote: "Fresh paper forgives yesterday's messy handwriting.", author: "Blank Roll", mood: "Renewed"),
        FortuneEntry(quote: "Trust the calm version of yourself when choosing what comes next.", author: "Still Water", mood: "Serene")
    ]

    private static let fortuneBankDE: [FortuneEntry] = [
        FortuneEntry(quote: "Eine kleine Papierliste schlägt jeden lauten Browser-Tab um Längen.", author: "Schreibtisch-Orakel", mood: "Fokussiert"),
        FortuneEntry(quote: "Dein bester Einfall wartet direkt hinter einer echten Pause.", author: "GlassPrint-Notiz", mood: "Klar"),
        FortuneEntry(quote: "Wer die unangenehme Aufgabe vor dem Mittag beginnt, gewinnt den Tag.", author: "Morgenzettel", mood: "Mutig"),
        FortuneEntry(quote: "Gute Ideen reisen schnell; guter Kaffee hilft ihnen beim Landen.", author: "Kaffee-Randnotiz", mood: "Warm"),
        FortuneEntry(quote: "Etwas, das du längst vergessen hast, löst diese Woche ein Problem.", author: "Archiv-Beleg", mood: "Neugierig"),
        FortuneEntry(quote: "Hake eine winzige Sache ab und der ganze Nachmittag wird leichter.", author: "Alltags-Alchemie", mood: "Ruhig"),
        FortuneEntry(quote: "Die Abkürzung, die du gestern ausgelassen hast, spart dir heute Ärger.", author: "Feines Handwerk", mood: "Wach"),
        FortuneEntry(quote: "Auf eine kurze, ehrliche Nachricht folgt bald ein echtes Kompliment.", author: "Hitze & Papier", mood: "Heiter"),
        FortuneEntry(quote: "Jage keiner Perfektion nach auf einem Zettel zum Abreißen.", author: "Rollenwächter", mood: "Leicht"),
        FortuneEntry(quote: "Deine Geduld mit einem langsamen Prozess zahlt sich bis Freitag doppelt aus.", author: "Weiter Horizont", mood: "Gelassen"),
        FortuneEntry(quote: "Schließe drei Tabs und genieße deine zusätzliche Klarheit.", author: "Analoger Tipp", mood: "Frisch"),
        FortuneEntry(quote: "Ein gemeinsames Essen macht einen kleinen Umweg zum Höhepunkt der Woche.", author: "Tisch Vier", mood: "Herzlich"),
        FortuneEntry(quote: "Schreib es auf Papier, dann verlangt dein Kopf keine Miete mehr dafür.", author: "Thermo-Muse", mood: "Erholt"),
        FortuneEntry(quote: "Kräftige Schrift hilft gegen kleine Zweifel, freundliche Worte gegen große.", author: "Zeilenvorschub", mood: "Gütig"),
        FortuneEntry(quote: "Schau zweimal in die stille Ecke des Raumes - dort liegt der beste Hinweis.", author: "Randbemerkung", mood: "Aufmerksam"),
        FortuneEntry(quote: "Eine schnelle Skizze erklärt heute mehr als drei lange Absätze.", author: "Punkteraster", mood: "Kreativ"),
        FortuneEntry(quote: "Die Antwort steckt schon zweimal gefaltet in deiner Tasche.", author: "Beleg #42", mood: "Glücklich"),
        FortuneEntry(quote: "Schwung liebt unperfektes Handeln mehr als makelloses Zögern.", author: "Papierschnitt", mood: "Entschlossen"),
        FortuneEntry(quote: "Sag ja zum Spaziergang; die beste Formulierung wartet draußen.", author: "Nachmittagswind", mood: "Offen"),
        FortuneEntry(quote: "Ein ordentlicher Tisch ist schön, ein erledigter Zettel ist schöner.", author: "Werkstatt-Regel", mood: "Geerdet"),
        FortuneEntry(quote: "Halte das Versprechen, das du deinem Zukunfts-Ich um neun gegeben hast.", author: "Tagesanbruch", mood: "Stark"),
        FortuneEntry(quote: "Jemand in deiner Nähe bemerkt genau das Detail, das du für unsichtbar hieltest.", author: "Kleines Signal", mood: "Dankbar"),
        FortuneEntry(quote: "Überarbeite den Plan, nicht nur die Worte drum herum.", author: "Blaupause", mood: "Klug"),
        FortuneEntry(quote: "Heute Abend zählen Resteessen, Lachen und stumme Benachrichtigungen.", author: "Feierabend-Cut", mood: "Gemütlich"),
        FortuneEntry(quote: "Stell die einfache Frage früh und schenk allen eine Stunde.", author: "Zweiter Entwurf", mood: "Direkt"),
        FortuneEntry(quote: "Deine Serie beginnt mit einem einzigen ehrlich gesetzten Haken.", author: "Gewohnheitsdruck", mood: "Zuversichtlich"),
        FortuneEntry(quote: "Frisches Papier verzeiht die schiefe Handschrift von gestern.", author: "Neue Rolle", mood: "Erneuert"),
        FortuneEntry(quote: "Vertraue der ruhigen Stimme in dir, wenn du den nächsten Schritt wählst.", author: "Stilles Wasser", mood: "Ausgeglichen")
    ]

    private static let fortuneBankRU: [FortuneEntry] = [
        FortuneEntry(quote: "Маленький список на бумаге всегда побеждает десять громких вкладок.", author: "Стол заметок", mood: "Собранный"),
        FortuneEntry(quote: "Самая ясная идея придёт сразу после настоящего перерыва.", author: "Оракул GlassPrint", mood: "Ясный"),
        FortuneEntry(quote: "Сегодня везёт тому, кто начнёт непростое дело до обеда.", author: "Утренний чек", mood: "Смелый"),
        FortuneEntry(quote: "Хорошие мысли летят быстро, а хороший кофе помогает им приземлиться.", author: "Кофейные поля", mood: "Тёплый"),
        FortuneEntry(quote: "То, что ты давно отложил в архив, пригодится на этой неделе.", author: "Архивный лист", mood: "Любопытный"),
        FortuneEntry(quote: "Вычеркни одну мелочь - и весь вечер сразу станет легче.", author: "Алхимия дня", mood: "Спокойный"),
        FortuneEntry(quote: "Короткий путь, который ты вчера пропустил, сегодня сберёг тебе нервы.", author: "Тихое ремесло", mood: "Чуткий"),
        FortuneEntry(quote: "После короткого и честного сообщения тебя ждёт приятный комплимент.", author: "Жар и бумага", mood: "Светлый"),
        FortuneEntry(quote: "Не гонись за идеалом на листке, который создан для отрыва.", author: "Хранитель ленты", mood: "Лёгкий"),
        FortuneEntry(quote: "Твоё терпение к медленному делу окупится вдвойне до пятницы.", author: "Дальний берег", mood: "Ровный"),
        FortuneEntry(quote: "Закрой три лишние вкладки и забери бонусную ясность.", author: "Аналоговый совет", mood: "Свежий"),
        FortuneEntry(quote: "Совместный ужин превращает случайный поворот в лучшее событие недели.", author: "Столик четыре", mood: "Щедрый"),
        FortuneEntry(quote: "Запиши мысль на бумаге - и голова перестанет брать за неё плату.", author: "Термо-муза", mood: "Отдохнувший"),
        FortuneEntry(quote: "Жирный шрифт выручит в мелочах, а доброе слово - в главном.", author: "Перевод строки", mood: "Добрый"),
        FortuneEntry(quote: "Посмотри внимательнее в тихий угол комнаты: там лучшая подсказка.", author: "Заметки на полях", mood: "Зоркий"),
        FortuneEntry(quote: "Один быстрый набросок сегодня объяснит больше, чем три абзаца.", author: "Сетка в точку", mood: "Творческий"),
        FortuneEntry(quote: "Ответ уже лежит у тебя в кармане, аккуратно сложенный вдвое.", author: "Чек #42", mood: "Удачливый"),
        FortuneEntry(quote: "Движение любит неидеальное действие больше, чем безупречные сомнения.", author: "Линия отрыва", mood: "Решительный"),
        FortuneEntry(quote: "Согласись на прогулку: лучшая формулировка ждёт на улице.", author: "Дневной ветер", mood: "Открытый"),
        FortuneEntry(quote: "Чистый стол радует глаз, но готовый список радует сильнее.", author: "Правило цеха", mood: "Уверенный"),
        FortuneEntry(quote: "Сдержи обещание, которое дал себе в девять утра.", author: "Рассвет", mood: "Твёрдый"),
        FortuneEntry(quote: "Кто-то рядом заметил именно ту деталь, которую ты считал незаметной.", author: "Тихий сигнал", mood: "Благодарный"),
        FortuneEntry(quote: "Упрости сам план, а не только слова вокруг него.", author: "Чертёж дня", mood: "Находчивый"),
        FortuneEntry(quote: "Сегодняшний вечер про вкусный ужин, смех и тихий режим телефона.", author: "Вечерний срез", mood: "Уютный"),
        FortuneEntry(quote: "Задай простой вопрос пораньше - и подари всем целый свободный час.", author: "Второй черновик", mood: "Прямой"),
        FortuneEntry(quote: "Твоя серия побед начинается с одной честно отмеченной галочки.", author: "Пресс привычек", mood: "Вдохновлённый"),
        FortuneEntry(quote: "Свежая лента прощает вчерашний торопливый почерк.", author: "Новый рулон", mood: "Обновлённый"),
        FortuneEntry(quote: "Доверяй своей спокойной версии, когда выбираешь следующий шаг.", author: "Тихая вода", mood: "Умиротворённый")
    ]
}
