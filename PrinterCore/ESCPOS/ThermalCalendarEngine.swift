import Foundation

/// Playful utility printouts available in the Calendar & Fun studio mode.
public enum CalendarFunKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case monthCalendar
    case weeklyPlanner
    case billSplitter
    case fortuneSlip

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .monthCalendar: "Month Calendar"
        case .weeklyPlanner: "Weekly Planner"
        case .billSplitter: "Bill Splitter"
        case .fortuneSlip: "Fortune Slip"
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
/// bill-split receipts, and deterministic fortune slips.
public enum ThermalCalendarEngine {
    // MARK: - Text Line Generators

    /// Builds monospace calendar lines strictly fitting `paperWidth.charactersPerLineFontA`
    /// (35 columns on 58mm, 48 columns on 80mm). Uses the proleptic Gregorian calendar.
    public static func calendarLines(
        year: Int,
        month: Int,
        highlightDay: Int?,
        paperWidth: PaperWidth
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
            return [centerLine("INVALID DATE", width: maxCols)]
        }

        let daysInMonth = dayRange.count
        let firstWeekdayOffset = calendar.component(.weekday, from: firstDay) - 1 // 0 = Sun ... 6 = Sat
        let monthTitle = "\(monthNames[clampedMonth - 1]) \(clampedYear)"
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
            dayHeaders = [" Sun  ", " Mon  ", " Tue  ", " Wed  ", " Thu  ", " Fri  ", " Sat  "]
        } else {
            leftMargin = ""
            cellWidth = 5
            dayHeaders = [" Su  ", " Mo  ", " Tu  ", " We  ", " Th  ", " Fr  ", " Sa  "]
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
            lines.append(clampLine("[\(highlighted)] = Marked Day", maxColumns: maxCols))
        }

        return lines
    }

    /// Builds a Mon-Sun checklist planner with pen-writing space, fitting strictly within
    /// `paperWidth.charactersPerLineFontA`.
    public static func weeklyPlannerLines(
        weekTitle: String,
        paperWidth: PaperWidth
    ) -> [String] {
        let maxCols = paperWidth.charactersPerLineFontA
        let trimmed = weekTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmed.isEmpty ? "WEEKLY PLANNER" : trimmed

        var lines: [String] = []
        let wrappedTitle = TextLayoutEngine.wrap(resolvedTitle, maxColumns: maxCols)
        for titleLine in wrappedTitle {
            lines.append(centerLine(titleLine, width: maxCols))
        }
        lines.append(TextLayoutEngine.horizontalRule(columns: maxCols, character: "="))
        lines.append(contentsOf: weeklyPlannerChecklistLines(paperWidth: paperWidth))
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

    /// Picks a fortune quote deterministically via SplitMix64 along with 6 unique sorted
    /// lucky numbers in `1...59`.
    public static func randomFortune(seed: UInt64 = UInt64.random(in: 1...UInt64.max)) -> FortuneSlip {
        var rng = SplitMix64(seed: seed)
        let entryIndex = Int.random(in: 0..<fortuneBank.count, using: &rng)
        let entry = fortuneBank[entryIndex]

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
                paperWidth: settings.paperWidth
            )
            for row in rows {
                builder.line(row, wrap: false)
            }

            if notesPrompt {
                builder.feed(lines: 1)
                builder.bold(true)
                builder.line("NOTES:", wrap: false)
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
        let maxCols = settings.paperWidth.charactersPerLineFontA
        let trimmedTitle = weekTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmedTitle.isEmpty ? "WEEKLY PLANNER" : trimmedTitle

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

            let rows = weeklyPlannerChecklistLines(paperWidth: settings.paperWidth)
            for row in rows {
                builder.line(row, wrap: false)
            }

            builder.feed(lines: 1)
            builder.bold(true)
            builder.line("WEEK GOAL:", wrap: false)
            builder.bold(false)
            let blankRule = TextLayoutEngine.horizontalRule(columns: maxCols, character: "_")
            builder.feed(lines: 1)
            builder.line(blankRule, wrap: false)
            builder.feed(lines: 1)
            builder.alignment(.center)
            builder.font(.fontB)
            builder.line("One small win each day.")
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
        let breakdown = computeBillSplit(input)
        let safeTipPercent = input.tipPercent.isFinite ? max(0, input.tipPercent) : 0
        let safePeople = max(1, input.peopleCount)
        let trimmedTitle = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmedTitle.isEmpty ? "BILL SPLIT" : trimmedTitle
        let cleanParticipants = input.participantNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let trimmedPayer = input.pickedPayerName.trimmingCharacters(in: .whitespacesAndNewlines)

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

            builder.columns(left: "Subtotal", right: formatCurrency(breakdown.subtotal))
            builder.columns(left: "Tip (\(formatPercent(safeTipPercent))%)", right: formatCurrency(breakdown.tipAmount))
            builder.horizontalRule(character: "-")
            builder.bold(true)
            builder.columns(left: "TOTAL", right: formatCurrency(breakdown.total))
            builder.bold(false)
            builder.columns(left: "People", right: "\(safePeople)")
            builder.bold(true)
            builder.columns(left: "EACH PAYS", right: formatCurrency(breakdown.perPerson))
            builder.bold(false)

            builder.horizontalRule(character: "=")

            if !cleanParticipants.isEmpty {
                builder.line("SPLIT BETWEEN:")
                builder.line(cleanParticipants.joined(separator: ", "))
            }

            if !trimmedPayer.isEmpty {
                builder.horizontalRule(character: "-")
                builder.alignment(.center)
                builder.bold(true)
                builder.line("PAYER PICKED")
                builder.inverse(true)
                builder.line(" \(trimmedPayer.uppercased()) ")
                builder.inverse(false)
                builder.bold(false)
            }

            builder.feed(lines: 1)
            builder.alignment(.center)
            builder.font(.fontB)
            builder.line("Split fairly. Tip kindly.")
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
            builder.line("FORTUNE SLIP")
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
                builder.columns(left: "Mood", right: moodText)
            }

            if !fortune.luckyNumbers.isEmpty {
                builder.alignment(.center)
                builder.font(.fontB)
                builder.line("LUCKY NUMBERS")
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
            builder.line("Tear, fold, keep in pocket.")
            builder.font(.fontA)

            finalize(&builder, settings: settings)
        }
    }

    // MARK: - Private Layout & Formatting Helpers

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static let gregorianUTCCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private static let monthNames = [
        "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
        "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"
    ]

    private static let weekdayLabels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private static func weeklyPlannerChecklistLines(paperWidth: PaperWidth) -> [String] {
        let maxCols = paperWidth.charactersPerLineFontA
        let lineFillCount = max(1, maxCols - 8)
        let writeLine = String(repeating: "_", count: lineFillCount)
        let divider = TextLayoutEngine.horizontalRule(columns: maxCols, character: "-")

        var lines: [String] = []
        lines.reserveCapacity(weekdayLabels.count * 3 - 1)
        for (index, day) in weekdayLabels.enumerated() {
            lines.append(clampLine("\(day) [ ] \(writeLine)", maxColumns: maxCols))
            lines.append(clampLine("    [ ] \(writeLine)", maxColumns: maxCols))
            if index < weekdayLabels.count - 1 {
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

    private static func formatCurrency(_ value: Double) -> String {
        String(format: "$%.2f", locale: posixLocale, value)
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

    // MARK: - Curated Fortune Bank (28 Entries)

    private struct FortuneEntry: Sendable {
        let quote: String
        let author: String
        let mood: String
    }

    private static let fortuneBank: [FortuneEntry] = [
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
}
