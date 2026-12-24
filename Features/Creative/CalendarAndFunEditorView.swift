import SwiftUI

public struct CalendarAndFunEditorView: View {
    @Binding private var model: CalendarFunEditorModel
    @State private var subtotalText: String
    @State private var participantsText: String
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case calendarTitle
        case weekTitle
        case billTitle
        case subtotal
        case participants
    }

    private static let tipPresets: [Double] = [10, 15, 18, 20, 25]
    private static let yearRange: ClosedRange<Int> = 1970...2100
    private static let peopleRange: ClosedRange<Int> = 1...16
    private static let gregorianCalendar = Calendar(identifier: .gregorian)

    @MainActor
    private static let currencyFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = .current
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    @MainActor
    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter
    }()

    public init(model: Binding<CalendarFunEditorModel>) {
        self._model = model
        self._subtotalText = State(
            initialValue: Self.formatEditableAmount(model.wrappedValue.billSplit.subtotal)
        )
        self._participantsText = State(
            initialValue: model.wrappedValue.billSplit.participantNames.joined(separator: ", ")
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            kindSelectorCard

            switch model.kind {
            case .monthCalendar:
                monthCalendarCard
            case .weeklyPlanner:
                weeklyPlannerCard
            case .billSplitter:
                billSplitterCard
            case .fortuneSlip:
                fortuneSlipCard
            }
        }
        .onChange(of: model.billSplit.subtotal) { _, newValue in
            let parsed = Self.parseAmount(subtotalText) ?? 0
            if abs(parsed - newValue) > 0.0001 {
                subtotalText = Self.formatEditableAmount(newValue)
            }
        }
        .onChange(of: model.billSplit.participantNames) { _, newValue in
            let parsed = Self.parseParticipants(participantsText)
            if parsed != newValue {
                participantsText = newValue.joined(separator: ", ")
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

    // MARK: - Kind Selector

    private var kindSelectorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Format")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CalendarFunKind.allCases) { kind in
                        let isSelected = model.kind == kind
                        Button {
                            guard model.kind != kind else { return }
                            HapticEngine.impactLight()
                            focusedField = nil
                            model.kind = kind
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: kind.systemImage)
                                    .font(.caption.weight(.semibold))
                                Text(shortLabel(for: kind))
                                    .font(.subheadline.weight(.semibold))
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
                .padding(.vertical, 1)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Month Calendar

    private var monthCalendarCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Month Calendar", systemImage: "calendar")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Today") {
                    HapticEngine.impactLight()
                    let now = Self.gregorianCalendar.dateComponents([.year, .month], from: Date())
                    if let year = now.year {
                        model.year = min(max(year, Self.yearRange.lowerBound), Self.yearRange.upperBound)
                    }
                    if let month = now.month {
                        model.month = min(max(month, 1), 12)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                .contentShape(Capsule())
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Calendar Title")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("e.g. Studio Schedule", text: $model.calendarTitle)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .calendarTitle)
                    .submitLabel(.done)
            }

            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    stepperArrowButton(
                        systemImage: "chevron.left",
                        accessibilityLabel: "Previous month",
                        isEnabled: model.year > Self.yearRange.lowerBound || clampedMonth > 1
                    ) {
                        stepMonth(by: -1)
                    }

                    VStack(spacing: 2) {
                        Text(monthName(for: clampedMonth))
                            .font(.headline.weight(.bold))
                        Text(verbatim: "\(model.year)")
                            .font(.caption.monospacedDigit().weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    stepperArrowButton(
                        systemImage: "chevron.right",
                        accessibilityLabel: "Next month",
                        isEnabled: model.year < Self.yearRange.upperBound || clampedMonth < 12
                    ) {
                        stepMonth(by: 1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemFill))
                )

                HStack(spacing: 12) {
                    Label("Year", systemImage: "calendar.badge.clock")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Stepper(value: $model.year, in: Self.yearRange) {
                        Text(verbatim: "\(model.year)")
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                    }
                    .fixedSize()
                    .onChange(of: model.year) { _, _ in
                        HapticEngine.impactLight()
                    }
                }
            }

            Divider()

            Toggle(isOn: $model.includeNotesLines) {
                Label("Include Notes Lines", systemImage: "line.3.horizontal")
                    .font(.subheadline.weight(.medium))
            }
            .tint(.accentColor)
            .onChange(of: model.includeNotesLines) { _, _ in
                HapticEngine.impactLight()
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Weekly Planner

    private var weeklyPlannerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Weekly Planner", systemImage: "checklist")
                .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 6) {
                Text("Week Title")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("e.g. Week of Dec 21", text: $model.weekTitle)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .weekTitle)
                    .submitLabel(.done)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Quick Presets")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        weeklyPresetChip(label: "This Week", title: weekTitlePreset(weeksFromNow: 0))
                        weeklyPresetChip(label: "Next Week", title: weekTitlePreset(weeksFromNow: 1))
                        weeklyPresetChip(label: "Sprint Plan", title: "Sprint Plan")
                    }
                    .padding(.vertical, 1)
                }
            }

            Text("Prints Monday–Sunday checklist rows with open writing space for pen notes.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    private func weeklyPresetChip(label: String, title: String) -> some View {
        let isSelected = model.weekTitle == title
        return Button {
            HapticEngine.impactLight()
            model.weekTitle = title
            focusedField = nil
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(isSelected ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            isSelected ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08),
                            lineWidth: 0.75
                        )
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bill Splitter

    private var billSplitterCard: some View {
        let breakdown = ThermalCalendarEngine.computeBillSplit(model.billSplit)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Label("Bill Details", systemImage: "dollarsign.circle")
                    .font(.subheadline.weight(.semibold))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Title")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField("e.g. Dinner Split", text: $model.billSplit.title)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .billTitle)
                        .submitLabel(.next)
                        .onSubmit {
                            focusedField = .subtotal
                        }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Subtotal")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text(currencySymbol)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.secondary)
                        TextField("0.00", text: $subtotalText)
                            .font(.body.monospacedDigit().weight(.semibold))
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                            .focused($focusedField, equals: .subtotal)
                            .onChange(of: subtotalText) { _, newText in
                                let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                                if trimmed.isEmpty {
                                    model.billSplit.subtotal = 0
                                } else if let parsed = Self.parseAmount(trimmed) {
                                    model.billSplit.subtotal = max(0, parsed)
                                }
                            }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Tip")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(model.billSplit.tipPercent.rounded()))%")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }

                    HStack(spacing: 6) {
                        ForEach(Self.tipPresets, id: \.self) { tip in
                            let isSelected = abs(model.billSplit.tipPercent - tip) < 0.01
                            Button {
                                HapticEngine.impactLight()
                                model.billSplit.tipPercent = tip
                            } label: {
                                Text("\(Int(tip))%")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(isSelected ? Color.white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? Color.accentColor : Color(.tertiarySystemFill))
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                }

                HStack {
                    Label("People", systemImage: "person.2")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Stepper(value: $model.billSplit.peopleCount, in: Self.peopleRange) {
                        Text("\(model.billSplit.peopleCount)")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .frame(minWidth: 24, alignment: .trailing)
                    }
                    .fixedSize()
                    .onChange(of: model.billSplit.peopleCount) { _, _ in
                        HapticEngine.impactLight()
                    }
                }
            }
            .padding(14)
            .background(cardSurface)

            // Live Breakdown Card
            VStack(alignment: .leading, spacing: 10) {
                Text("Live Breakdown")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                breakdownRow(label: "Subtotal", value: formatCurrency(breakdown.subtotal), emphasized: false)
                breakdownRow(
                    label: "Tip (\(Int(model.billSplit.tipPercent.rounded()))%)",
                    value: formatCurrency(breakdown.tipAmount),
                    emphasized: false
                )
                breakdownRow(label: "Total", value: formatCurrency(breakdown.total), emphasized: false)

                Divider()

                HStack(alignment: .firstTextBaseline) {
                    Text("Per Person")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(formatCurrency(breakdown.perPerson))
                        .font(.title3.monospacedDigit().weight(.bold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(14)
            .background(cardSurface)

            // Participants & Randomizer Card
            VStack(alignment: .leading, spacing: 12) {
                Label("Who Pays?", systemImage: "dice")
                    .font(.subheadline.weight(.semibold))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Participant Names (optional, comma-separated)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField("Alex, Sam, Jordan, Taylor", text: $participantsText)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .participants)
                        .submitLabel(.done)
                        .onChange(of: participantsText) { _, newValue in
                            model.billSplit.participantNames = Self.parseParticipants(newValue)
                        }
                }

                if !model.billSplit.pickedPayerName.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.orange)
                        Text("Lucky payer:")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(model.billSplit.pickedPayerName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            HapticEngine.impactLight()
                            model.billSplit.pickedPayerName = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear picked payer")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.orange.opacity(0.14))
                    )
                }

                Button {
                    pickRandomPayer()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "die.face.5.fill")
                        Text("Pick Who Pays!")
                            .fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(
                        Capsule()
                            .fill(Color.accentColor)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .background(cardSurface)
        }
    }

    private func breakdownRow(label: String, value: String, emphasized: Bool) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(emphasized ? .subheadline.monospacedDigit().weight(.bold) : .subheadline.monospacedDigit().weight(.medium))
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Fortune Slip

    private var fortuneSlipCard: some View {
        let fortune = model.currentFortune

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Fortune Slip", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if !fortune.mood.isEmpty {
                    Text(fortune.mood)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("\u{201C}\(fortune.quote)\u{201D}")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                if !fortune.author.isEmpty {
                    Text("— \(fortune.author)")
                        .font(.caption.italic())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.tertiarySystemFill))
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Lucky Numbers")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(fortune.luckyNumbers, id: \.self) { number in
                            Text(String(format: "%02d", number))
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(.primary)
                                .frame(minWidth: 34, minHeight: 34)
                                .background(Circle().fill(Color(.tertiarySystemFill)))
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                                )
                        }
                    }
                    .padding(.vertical, 1)
                }
            }

            Button {
                drawNewFortune()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text("New Fortune")
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(
                    Capsule()
                        .fill(Color.accentColor)
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Helpers

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.tertiarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    private func stepperArrowButton(
        systemImage: String,
        accessibilityLabel: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticEngine.impactLight()
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isEnabled ? .primary : .tertiary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color(.secondarySystemGroupedBackground)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(accessibilityLabel)
    }

    private var clampedMonth: Int {
        min(max(model.month, 1), 12)
    }

    private var currencySymbol: String {
        Self.currencyFormatter.currencySymbol ?? "$"
    }

    private func shortLabel(for kind: CalendarFunKind) -> String {
        switch kind {
        case .monthCalendar: "Month"
        case .weeklyPlanner: "Weekly"
        case .billSplitter: "Split Bill"
        case .fortuneSlip: "Fortune"
        }
    }

    private func monthName(for month: Int) -> String {
        let symbols = Self.gregorianCalendar.monthSymbols
        let index = min(max(month - 1, 0), symbols.count - 1)
        return symbols[index]
    }

    private func stepMonth(by delta: Int) {
        var nextMonth = clampedMonth + delta
        var nextYear = model.year
        if nextMonth < 1 {
            if nextYear > Self.yearRange.lowerBound {
                nextYear -= 1
                nextMonth = 12
            } else {
                nextMonth = 1
            }
        } else if nextMonth > 12 {
            if nextYear < Self.yearRange.upperBound {
                nextYear += 1
                nextMonth = 1
            } else {
                nextMonth = 12
            }
        }
        model.month = nextMonth
        model.year = nextYear
    }

    private func weekTitlePreset(weeksFromNow: Int) -> String {
        let baseDate = Self.gregorianCalendar.date(byAdding: .day, value: weeksFromNow * 7, to: Date()) ?? Date()
        let components = Self.gregorianCalendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: baseDate)
        let startOfWeek = Self.gregorianCalendar.date(from: components) ?? baseDate
        let label = Self.shortDateFormatter.string(from: startOfWeek)
        return "Week of \(label)"
    }

    private func pickRandomPayer() {
        HapticEngine.impactLight()
        focusedField = nil
        let names = model.billSplit.participantNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if names.isEmpty {
            let count = max(1, model.billSplit.peopleCount)
            let guests = (1...count).map { "Guest \($0)" }
            let pool = count > 1 ? guests.filter { $0 != model.billSplit.pickedPayerName } : guests
            model.billSplit.pickedPayerName = pool.randomElement() ?? "Guest 1"
            return
        }

        if names.count == 1 {
            model.billSplit.pickedPayerName = names[0]
            return
        }

        let alternatives = names.filter { $0 != model.billSplit.pickedPayerName }
        model.billSplit.pickedPayerName = (alternatives.randomElement() ?? names.randomElement()) ?? names[0]
    }

    private func drawNewFortune() {
        HapticEngine.impactLight()
        let previousQuote = model.currentFortune.quote
        var candidate = ThermalCalendarEngine.randomFortune()
        var attempts = 0
        while candidate.quote == previousQuote && attempts < 4 {
            candidate = ThermalCalendarEngine.randomFortune()
            attempts += 1
        }
        model.currentFortune = candidate
    }

    private func formatCurrency(_ value: Double) -> String {
        Self.currencyFormatter.string(from: NSNumber(value: value)) ?? String(format: "$%.2f", value)
    }

    private static func formatEditableAmount(_ value: Double) -> String {
        value > 0 ? String(format: "%.2f", value) : ""
    }

    private static func parseAmount(_ text: String) -> Double? {
        let symbol = Locale.current.currency?.identifier ?? ""
        var cleaned = text
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "£", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: " ", with: "")
        if !symbol.isEmpty {
            cleaned = cleaned.replacingOccurrences(of: symbol, with: "")
        }
        if cleaned.contains(".") && cleaned.contains(",") {
            cleaned = cleaned.replacingOccurrences(of: ",", with: "")
        } else if cleaned.contains(",") {
            cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
        }
        return Double(cleaned)
    }

    private static func parseParticipants(_ text: String) -> [String] {
        text
            .split(whereSeparator: { $0 == "," || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
