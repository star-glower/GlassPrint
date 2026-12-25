import SwiftUI

public struct CalendarAndFunEditorView: View {
    @Environment(\.appLanguage) private var lang
    @Binding private var model: CalendarFunEditorModel
    @State private var subtotalText: String
    @State private var participantsText: String
    @State private var revealTriviaAnswer = false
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
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    @MainActor
    private static var monthFormatters: [AppLanguage: DateFormatter] = [:]

    @MainActor
    private static var shortDateFormatters: [AppLanguage: DateFormatter] = [:]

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
            case .triviaCard:
                triviaCardSection
            case .wouldYouRather:
                wouldYouRatherCard
            }
        }
        .onChange(of: model.triviaCard.seed) { _, _ in
            revealTriviaAnswer = false
        }
        .onChange(of: model.billSplit.subtotal) { _, newValue in
            let parsed = Self.parseAmount(subtotalText, language: lang) ?? 0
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
                Button(L10n.t(.done, lang)) {
                    focusedField = nil
                }
                .fontWeight(.semibold)
            }
        }
    }

    // MARK: - Kind Selector

    private var kindSelectorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.pick(en: "Format", de: "Format", ru: "Формат", language: lang))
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
                                Text(kind.displayName(for: lang))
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
                Label(
                    L10n.pick(en: "Month Calendar", de: "Monatskalender", ru: "Календарь на месяц", language: lang),
                    systemImage: "calendar"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Button(L10n.pick(en: "Today", de: "Heute", ru: "Сегодня", language: lang)) {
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
                Text(L10n.pick(en: "Calendar Title", de: "Kalendertitel", ru: "Название календаря", language: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField(
                    L10n.pick(en: "e.g. Studio Schedule", de: "z. B. Studioplan", ru: "напр. План студии", language: lang),
                    text: $model.calendarTitle
                )
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .calendarTitle)
                .submitLabel(.done)
            }

            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    stepperArrowButton(
                        systemImage: "chevron.left",
                        accessibilityLabel: L10n.pick(en: "Previous month", de: "Vorheriger Monat", ru: "Предыдущий месяц", language: lang),
                        isEnabled: model.year > Self.yearRange.lowerBound || clampedMonth > 1
                    ) {
                        stepMonth(by: -1)
                    }

                    VStack(spacing: 2) {
                        Text(monthName(for: clampedMonth, language: lang))
                            .font(.headline.weight(.bold))
                        Text(verbatim: "\(model.year)")
                            .font(.caption.monospacedDigit().weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    stepperArrowButton(
                        systemImage: "chevron.right",
                        accessibilityLabel: L10n.pick(en: "Next month", de: "Nächster Monat", ru: "Следующий месяц", language: lang),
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
                    Label(
                        L10n.pick(en: "Year", de: "Jahr", ru: "Год", language: lang),
                        systemImage: "calendar.badge.clock"
                    )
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
                Label(
                    L10n.pick(en: "Include Notes Lines", de: "Notizzeilen einfügen", ru: "Строки для заметок", language: lang),
                    systemImage: "line.3.horizontal"
                )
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
            Label(
                L10n.pick(en: "Weekly Planner", de: "Wochenplaner", ru: "План недели", language: lang),
                systemImage: "checklist"
            )
            .font(.subheadline.weight(.semibold))

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.pick(en: "Week Title", de: "Wochentitel", ru: "Название недели", language: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField(
                    L10n.pick(en: "e.g. Week of Dec 21", de: "z. B. Woche ab 21. Dez.", ru: "напр. Неделя с 21 дек.", language: lang),
                    text: $model.weekTitle
                )
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .weekTitle)
                .submitLabel(.done)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.pick(en: "Quick Presets", de: "Schnellwahl", ru: "Быстрый выбор", language: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        weeklyPresetChip(
                            label: L10n.pick(en: "This Week", de: "Diese Woche", ru: "Эта неделя", language: lang),
                            title: weekTitlePreset(weeksFromNow: 0, language: lang)
                        )
                        weeklyPresetChip(
                            label: L10n.pick(en: "Next Week", de: "Nächste Woche", ru: "След. неделя", language: lang),
                            title: weekTitlePreset(weeksFromNow: 1, language: lang)
                        )
                        weeklyPresetChip(
                            label: L10n.pick(en: "Sprint Plan", de: "Sprintplan", ru: "Спринт-план", language: lang),
                            title: L10n.pick(en: "Sprint Plan", de: "Sprintplan", ru: "Спринт-план", language: lang)
                        )
                    }
                    .padding(.vertical, 1)
                }
            }

            Text(
                L10n.pick(
                    en: "Prints Monday–Sunday checklist rows with open writing space for pen notes.",
                    de: "Druckt Checklistenzeilen von Montag bis Sonntag mit Platz für handschriftliche Notizen.",
                    ru: "Печатает чеклист с понедельника по воскресенье и место для записей от руки.",
                    language: lang
                )
            )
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
                Label(
                    L10n.pick(en: "Bill Details", de: "Rechnungsdetails", ru: "Детали счёта", language: lang),
                    systemImage: "dollarsign.circle"
                )
                .font(.subheadline.weight(.semibold))

                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.pick(en: "Title", de: "Titel", ru: "Название", language: lang))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField(
                        L10n.pick(en: "e.g. Dinner Split", de: "z. B. Abendessen", ru: "напр. Ужин", language: lang),
                        text: $model.billSplit.title
                    )
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .billTitle)
                    .submitLabel(.next)
                    .onSubmit {
                        focusedField = .subtotal
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.pick(en: "Subtotal", de: "Zwischensumme", ru: "Подытог", language: lang))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        if lang == .english {
                            Text(currencySymbol)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        TextField("0.00", text: $subtotalText)
                            .font(.body.monospacedDigit().weight(.semibold))
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                            .focused($focusedField, equals: .subtotal)
                            .onChange(of: subtotalText) { _, newText in
                                let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                                if trimmed.isEmpty {
                                    model.billSplit.subtotal = 0
                                } else if let parsed = Self.parseAmount(trimmed, language: lang) {
                                    model.billSplit.subtotal = max(0, parsed)
                                }
                            }
                        if lang != .english {
                            Text(currencySymbol)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.pick(en: "Tip", de: "Trinkgeld", ru: "Чаевые", language: lang))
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
                    Label(
                        L10n.pick(en: "People", de: "Personen", ru: "Человек", language: lang),
                        systemImage: "person.2"
                    )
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
                Text(L10n.pick(en: "Live Breakdown", de: "Live-Aufteilung", ru: "Расчёт", language: lang))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                breakdownRow(
                    label: L10n.pick(en: "Subtotal", de: "Zwischensumme", ru: "Подытог", language: lang),
                    value: formatCurrency(breakdown.subtotal),
                    emphasized: false
                )
                breakdownRow(
                    label: L10n.pick(
                        en: "Tip (\(Int(model.billSplit.tipPercent.rounded()))%)",
                        de: "Trinkgeld (\(Int(model.billSplit.tipPercent.rounded())) %)",
                        ru: "Чаевые (\(Int(model.billSplit.tipPercent.rounded()))%)",
                        language: lang
                    ),
                    value: formatCurrency(breakdown.tipAmount),
                    emphasized: false
                )
                breakdownRow(
                    label: L10n.pick(en: "Total", de: "Gesamt", ru: "Итого", language: lang),
                    value: formatCurrency(breakdown.total),
                    emphasized: false
                )

                Divider()

                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.pick(en: "Per Person", de: "Pro Person", ru: "С человека", language: lang))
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
                Label(
                    L10n.pick(en: "Who Pays?", de: "Wer zahlt?", ru: "Кто платит?", language: lang),
                    systemImage: "dice"
                )
                .font(.subheadline.weight(.semibold))

                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        L10n.pick(
                            en: "Participant Names (optional, comma-separated)",
                            de: "Namen (optional, kommagetrennt)",
                            ru: "Имена участников (необязательно, через запятую)",
                            language: lang
                        )
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    TextField(
                        L10n.pick(
                            en: "Alex, Sam, Jordan, Taylor",
                            de: "Anna, Lukas, Mia, Jonas",
                            ru: "Аня, Максим, Лена, Дима",
                            language: lang
                        ),
                        text: $participantsText
                    )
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
                        Text(L10n.pick(en: "Lucky payer:", de: "Es zahlt:", ru: "Платит:", language: lang))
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
                        .accessibilityLabel(
                            L10n.pick(
                                en: "Clear picked payer",
                                de: "Ausgewählten Zahler löschen",
                                ru: "Сбросить выбранного",
                                language: lang
                            )
                        )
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
                        Text(L10n.pick(en: "Pick Who Pays!", de: "Wer zahlt?", ru: "Кто платит?", language: lang))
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
                Label(
                    L10n.pick(en: "Fortune Slip", de: "Glückszettel", ru: "Предсказание", language: lang),
                    systemImage: "sparkles"
                )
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
                Text(L10n.pick(en: "Lucky Numbers", de: "Glückszahlen", ru: "Счастливые числа", language: lang))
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
                    Text(L10n.pick(en: "New Fortune", de: "Neuer Spruch", ru: "Новое предсказание", language: lang))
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

    // MARK: - Trivia Card

    private var triviaCardSection: some View {
        let card = model.triviaCard

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    L10n.pick(en: "Trivia Card", de: "Quizkarte", ru: "Викторина", language: lang),
                    systemImage: "questionmark.circle"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                if !card.category.isEmpty {
                    Text(card.category)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                }
            }

            Text(card.question)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemFill))
                )

            VStack(spacing: 8) {
                ForEach(Array(card.options.enumerated()), id: \.offset) { index, option in
                    let isCorrect = (index == card.correctIndex)
                    let highlighted = revealTriviaAnswer && isCorrect

                    HStack(spacing: 10) {
                        Text(optionLetter(for: index))
                            .font(.caption.monospaced().weight(.bold))
                            .foregroundStyle(highlighted ? Color.white : Color.primary)
                            .frame(width: 24, height: 24)
                            .background(
                                Circle()
                                    .fill(highlighted ? Color.green : Color(.secondarySystemGroupedBackground))
                            )

                        Text(option)
                            .font(.subheadline.weight(highlighted ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 0)

                        if highlighted {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(highlighted ? Color.green.opacity(0.14) : Color(.tertiarySystemFill))
                    )
                }
            }

            if card.options.indices.contains(card.correctIndex) {
                Button {
                    HapticEngine.impactLight()
                    revealTriviaAnswer.toggle()
                } label: {
                    Label(
                        revealTriviaAnswer
                            ? L10n.pick(en: "Hide Answer", de: "Antwort verbergen", ru: "Скрыть ответ", language: lang)
                            : L10n.pick(en: "Peek Answer", de: "Antwort ansehen", ru: "Посмотреть ответ", language: lang),
                        systemImage: revealTriviaAnswer ? "eye.slash" : "eye"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: $model.includeAnswerFold) {
                    Label(
                        L10n.pick(
                            en: "Include Answer Fold",
                            de: "Antwort zum Falten einfügen",
                            ru: "Добавить сгиб с ответом",
                            language: lang
                        ),
                        systemImage: "rectangle.split.1x2"
                    )
                    .font(.subheadline.weight(.medium))
                }
                .tint(.accentColor)
                .onChange(of: model.includeAnswerFold) { _, _ in
                    HapticEngine.impactLight()
                }

                Text(
                    L10n.pick(
                        en: "Prints a fold-to-reveal answer box at the bottom of the slip.",
                        de: "Druckt die Lösung zum Umfalten am unteren Ende der Karte.",
                        ru: "Печатает скрытый ответ внизу карточки, чтобы загнуть край.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Button {
                drawNewTrivia()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text(L10n.pick(en: "New Trivia", de: "Neue Frage", ru: "Новый вопрос", language: lang))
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

    // MARK: - Would You Rather

    private var wouldYouRatherCard: some View {
        let prompt = model.wouldYouRather

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    L10n.pick(en: "Would You Rather", de: "Entweder / Oder", ru: "Что выберешь?", language: lang),
                    systemImage: "bubble.left.and.bubble.right"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                if !prompt.category.isEmpty {
                    Text(prompt.category)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                }
            }

            VStack(spacing: 10) {
                promptOptionRow(letter: "A", text: prompt.optionA, tint: Color.accentColor)

                Text(L10n.pick(en: "OR", de: "ODER", ru: "ИЛИ", language: lang))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))

                promptOptionRow(letter: "B", text: prompt.optionB, tint: Color.orange)
            }

            Text(
                L10n.pick(
                    en: "Prints voting checkboxes for A and B plus a tally and \"Why?\" line.",
                    de: "Druckt Ankreuzfelder für A und B sowie eine Strichliste und eine „Warum?“-Zeile.",
                    ru: "Печатает чекбоксы для A и B, поле подсчёта голосов и строку «Почему?».",
                    language: lang
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            Button {
                drawNewWouldYouRather()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text(L10n.pick(en: "New Prompt", de: "Neue Frage", ru: "Новый вопрос", language: lang))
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

    private func promptOptionRow(letter: String, text: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(letter)
                .font(.caption.monospaced().weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(tint))

            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.tertiarySystemFill))
        )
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
        ThermalCalendarEngine.currencySymbol(for: lang)
    }

    private func optionLetter(for index: Int) -> String {
        let letters = ["A", "B", "C", "D", "E", "F"]
        return letters.indices.contains(index) ? letters[index] : "\(index + 1)"
    }

    @MainActor
    private static func monthFormatter(for language: AppLanguage) -> DateFormatter {
        if let existing = monthFormatters[language] {
            return existing
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.dateFormat = "LLLL"
        monthFormatters[language] = formatter
        return formatter
    }

    @MainActor
    private static func shortDateFormatter(for language: AppLanguage) -> DateFormatter {
        if let existing = shortDateFormatters[language] {
            return existing
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        shortDateFormatters[language] = formatter
        return formatter
    }

    private func monthName(for month: Int, language: AppLanguage) -> String {
        var components = DateComponents()
        components.year = model.year
        components.month = min(max(month, 1), 12)
        components.day = 15
        components.hour = 12
        let date = Self.gregorianCalendar.date(from: components) ?? Date()
        return Self.monthFormatter(for: language)
            .string(from: date)
            .capitalized(with: Locale(identifier: language.localeIdentifier))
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

    private func weekTitlePreset(weeksFromNow: Int, language: AppLanguage) -> String {
        let baseDate = Self.gregorianCalendar.date(byAdding: .day, value: weeksFromNow * 7, to: Date()) ?? Date()
        let components = Self.gregorianCalendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: baseDate)
        let startOfWeek = Self.gregorianCalendar.date(from: components) ?? baseDate
        let label = Self.shortDateFormatter(for: language).string(from: startOfWeek)
        return L10n.pick(
            en: "Week of \(label)",
            de: "Woche ab \(label)",
            ru: "Неделя с \(label)",
            language: language
        )
    }

    private func pickRandomPayer() {
        HapticEngine.impactLight()
        focusedField = nil
        let names = model.billSplit.participantNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if names.isEmpty {
            let count = max(1, model.billSplit.peopleCount)
            let guestPrefix = L10n.pick(en: "Guest", de: "Gast", ru: "Гость", language: lang)
            let guests = (1...count).map { "\(guestPrefix) \($0)" }
            let pool = count > 1 ? guests.filter { $0 != model.billSplit.pickedPayerName } : guests
            model.billSplit.pickedPayerName = pool.randomElement() ?? "\(guestPrefix) 1"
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
        var candidate = ThermalCalendarEngine.randomFortune(language: lang)
        var attempts = 0
        while candidate.quote == previousQuote && attempts < 4 {
            candidate = ThermalCalendarEngine.randomFortune(language: lang)
            attempts += 1
        }
        model.currentFortune = candidate
    }

    private func drawNewTrivia() {
        HapticEngine.impactLight()
        revealTriviaAnswer = false
        let previousQuestion = model.triviaCard.question
        var candidate = ThermalCalendarEngine.generateTrivia(language: lang)
        var attempts = 0
        while candidate.question == previousQuestion && attempts < 4 {
            candidate = ThermalCalendarEngine.generateTrivia(language: lang)
            attempts += 1
        }
        model.triviaCard = candidate
    }

    private func drawNewWouldYouRather() {
        HapticEngine.impactLight()
        let previousOptionA = model.wouldYouRather.optionA
        var candidate = ThermalCalendarEngine.generateWouldYouRather(language: lang)
        var attempts = 0
        while candidate.optionA == previousOptionA && attempts < 4 {
            candidate = ThermalCalendarEngine.generateWouldYouRather(language: lang)
            attempts += 1
        }
        model.wouldYouRather = candidate
    }

    private func formatCurrency(_ value: Double) -> String {
        let symbol = ThermalCalendarEngine.currencySymbol(for: lang)
        switch lang {
        case .english:
            return "\(symbol)\(String(format: "%.2f", locale: Self.posixLocale, value))"
        case .german, .russian:
            return String(format: "%.2f", locale: Self.posixLocale, value)
                .replacingOccurrences(of: ".", with: ",") + " \(symbol)"
        }
    }

    private static func formatEditableAmount(_ value: Double) -> String {
        value > 0 ? String(format: "%.2f", locale: posixLocale, value) : ""
    }

    private static func parseAmount(_ text: String, language: AppLanguage) -> Double? {
        let localeCurrency = Locale.current.currency?.identifier ?? ""
        let localizedSymbol = ThermalCalendarEngine.currencySymbol(for: language)
        var cleaned = text
            .replacingOccurrences(of: localizedSymbol, with: "")
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "£", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "₽", with: "")
            .replacingOccurrences(of: " ", with: "")
        if !localeCurrency.isEmpty {
            cleaned = cleaned.replacingOccurrences(of: localeCurrency, with: "")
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
