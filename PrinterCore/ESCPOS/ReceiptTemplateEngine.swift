import Foundation

public enum BuiltInTemplateKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case dailyTodo
    case kitchenTicket
    case wifiGuestCard
    case blankReceipt
    case boardingPass
    case pomodoroSprint
    case recipeCard
    case packingList
    case shippingLabel
    case habitTracker

    public var id: String { rawValue }

    public var category: String {
        category(for: .english)
    }

    public func category(for language: AppLanguage) -> String {
        switch self {
        case .dailyTodo, .pomodoroSprint, .habitTracker, .blankReceipt:
            L10n.pick(en: "Productivity", de: "Produktivität", ru: "Продуктивность", language: language)
        case .kitchenTicket, .wifiGuestCard:
            L10n.pick(en: "Hospitality", de: "Gastgewerbe", ru: "Гостеприимство", language: language)
        case .shippingLabel:
            L10n.pick(en: "Labels", de: "Etiketten", ru: "Этикетки", language: language)
        case .boardingPass, .recipeCard, .packingList:
            L10n.pick(en: "Lifestyle", de: "Alltag", ru: "Повседневное", language: language)
        }
    }

    public var title: String {
        title(for: .english)
    }

    public func title(for language: AppLanguage) -> String {
        switch self {
        case .dailyTodo:
            L10n.pick(en: "Daily To-Do", de: "Tagesaufgaben", ru: "Задачи на день", language: language)
        case .kitchenTicket:
            L10n.pick(en: "Kitchen Ticket", de: "Küchenbon", ru: "Заказ на кухню", language: language)
        case .wifiGuestCard:
            L10n.pick(en: "Wi-Fi Guest Card", de: "WLAN-Gästekarte", ru: "Гостевой Wi-Fi", language: language)
        case .blankReceipt:
            L10n.pick(en: "Blank Receipt", de: "Leerer Bon", ru: "Пустой чек", language: language)
        case .boardingPass:
            L10n.pick(en: "Boarding Pass", de: "Bordkarte", ru: "Посадочный талон", language: language)
        case .pomodoroSprint:
            L10n.pick(en: "Pomodoro Sprint", de: "Pomodoro-Sprint", ru: "Помодоро-спринт", language: language)
        case .recipeCard:
            L10n.pick(en: "Recipe Card", de: "Rezeptkarte", ru: "Карточка рецепта", language: language)
        case .packingList:
            L10n.pick(en: "Packing List", de: "Packliste", ru: "Список вещей", language: language)
        case .shippingLabel:
            L10n.pick(en: "Shipping Label", de: "Versandetikett", ru: "Этикетка доставки", language: language)
        case .habitTracker:
            L10n.pick(en: "Habit Tracker", de: "Gewohnheitstracker", ru: "Трекер привычек", language: language)
        }
    }

    public var subtitle: String {
        subtitle(for: .english)
    }

    public func subtitle(for language: AppLanguage) -> String {
        switch self {
        case .dailyTodo:
            L10n.pick(
                en: "Tear-off desk checklist",
                de: "Abreißbare Tages-Checkliste",
                ru: "Отрывной список дел",
                language: language
            )
        case .kitchenTicket:
            L10n.pick(
                en: "Bold order & prep slip",
                de: "Fettgedruckter Bestellzettel",
                ru: "Крупный чек заказа",
                language: language
            )
        case .wifiGuestCard:
            L10n.pick(
                en: "Scannable network login",
                de: "QR-Code zum Verbinden",
                ru: "Вход в сеть по QR-коду",
                language: language
            )
        case .blankReceipt:
            L10n.pick(
                en: "Start from a clean roll",
                de: "Auf leerem Bon starten",
                ru: "Начать с чистого листа",
                language: language
            )
        case .boardingPass:
            L10n.pick(
                en: "Flight, gate & QR pass",
                de: "Flug, Gate & QR-Code",
                ru: "Рейс, выход и QR-код",
                language: language
            )
        case .pomodoroSprint:
            L10n.pick(
                en: "25m deep-focus rounds",
                de: "25-Min.-Fokusblöcke",
                ru: "Блоки фокуса по 25 мин",
                language: language
            )
        case .recipeCard:
            L10n.pick(
                en: "Ingredients & prep steps",
                de: "Zutaten & Zubereitung",
                ru: "Ингредиенты и шаги",
                language: language
            )
        case .packingList:
            L10n.pick(
                en: "Grouped travel checklist",
                de: "Sortierte Reisecheckliste",
                ru: "Список вещей по группам",
                language: language
            )
        case .shippingLabel:
            L10n.pick(
                en: "TO/FROM box & tracking",
                de: "Absender, Empfänger & Tracking",
                ru: "Отправитель, получатель и трек",
                language: language
            )
        case .habitTracker:
            L10n.pick(
                en: "Weekly M–S check grid",
                de: "Wochenraster Mo–So",
                ru: "Сетка привычек Пн–Вс",
                language: language
            )
        }
    }

    public var icon: String {
        switch self {
        case .dailyTodo: "checklist"
        case .kitchenTicket: "fork.knife"
        case .wifiGuestCard: "wifi"
        case .blankReceipt: "doc.plaintext"
        case .boardingPass: "airplane"
        case .pomodoroSprint: "timer"
        case .recipeCard: "book.closed"
        case .packingList: "suitcase.rolling"
        case .shippingLabel: "shippingbox"
        case .habitTracker: "calendar.badge.checkmark"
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

    public static func preset(
        _ kind: BuiltInTemplateKind,
        language: AppLanguage = .english
    ) -> ReceiptTemplateDocument {
        switch (kind, language) {
        case (.dailyTodo, .german):
            return ReceiptTemplateDocument(
                kind: .dailyTodo,
                title: "TAGESFOKUS",
                subtitle: "Wichtigste Aufgaben heute",
                items: [
                    ReceiptLineItem(label: "Tagesplan prüfen", value: "09:00", isChecked: false),
                    ReceiptLineItem(label: "Dringende Mails erledigen", value: "P1", isChecked: false),
                    ReceiptLineItem(label: "Konzentrierter Arbeitsblock", value: "2 Std", isChecked: false),
                    ReceiptLineItem(label: "Tagesrückblick senden", value: "16:30", isChecked: false)
                ],
                footerNote: "Schritt für Schritt.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.dailyTodo, .russian):
            return ReceiptTemplateDocument(
                kind: .dailyTodo,
                title: "ФОКУС ДНЯ",
                subtitle: "Главные задачи на сегодня",
                items: [
                    ReceiptLineItem(label: "Проверить план на утро", value: "09:00", isChecked: false),
                    ReceiptLineItem(label: "Разобрать срочную почту", value: "P1", isChecked: false),
                    ReceiptLineItem(label: "Блок глубокой работы", value: "2 ч", isChecked: false),
                    ReceiptLineItem(label: "Подвести итоги дня", value: "16:30", isChecked: false)
                ],
                footerNote: "Одна задача за раз.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.dailyTodo, .english):
            return ReceiptTemplateDocument(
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

        case (.kitchenTicket, .german):
            return ReceiptTemplateDocument(
                kind: .kitchenTicket,
                title: "BESTELLUNG #042",
                subtitle: "Tisch 4 - Im Haus",
                items: [
                    ReceiptLineItem(label: "2x Espresso Tonic", value: "BAR"),
                    ReceiptLineItem(label: "1x Sauerteig-Toast", value: "WARM"),
                    ReceiptLineItem(label: "1x Mandelcroissant", value: "OFEN"),
                    ReceiptLineItem(label: "Ohne Eis bei Tonic #2", value: "INFO")
                ],
                footerNote: "Bitte zügig zubereiten.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.kitchenTicket, .russian):
            return ReceiptTemplateDocument(
                kind: .kitchenTicket,
                title: "ЗАКАЗ №042",
                subtitle: "Стол 4 — В зале",
                items: [
                    ReceiptLineItem(label: "2x Эспрессо-тоник", value: "БАР"),
                    ReceiptLineItem(label: "1x Тост на закваске", value: "ГОРЯЧ."),
                    ReceiptLineItem(label: "1x Миндальный круассан", value: "ТЁПЛ."),
                    ReceiptLineItem(label: "Тоник №2 без льда", value: "ПРИМ.")
                ],
                footerNote: "Подать по готовности.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.kitchenTicket, .english):
            return ReceiptTemplateDocument(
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

        case (.wifiGuestCard, .german):
            return ReceiptTemplateDocument(
                kind: .wifiGuestCard,
                title: "GAST-WLAN",
                subtitle: "Zum Verbinden scannen",
                items: [],
                footerNote: "Willkommen! Bei Fragen einfach melden.",
                wifiSSID: "StudioGast",
                wifiPassword: "Willkommen24",
                wifiSecurity: .wpa,
                includeTimestamp: false,
                includeQRCode: true
            )
        case (.wifiGuestCard, .russian):
            return ReceiptTemplateDocument(
                kind: .wifiGuestCard,
                title: "ГОСТЕВОЙ WI-FI",
                subtitle: "Сканируйте для входа",
                items: [],
                footerNote: "Добро пожаловать!",
                wifiSSID: "StudioGuest",
                wifiPassword: "WarmWelcome24",
                wifiSecurity: .wpa,
                includeTimestamp: false,
                includeQRCode: true
            )
        case (.wifiGuestCard, .english):
            return ReceiptTemplateDocument(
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

        case (.blankReceipt, .german):
            return ReceiptTemplateDocument(
                kind: .blankReceipt,
                title: "NEUE NOTIZ",
                subtitle: "",
                items: [],
                footerNote: "",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.blankReceipt, .russian):
            return ReceiptTemplateDocument(
                kind: .blankReceipt,
                title: "НОВАЯ ЗАМЕТКА",
                subtitle: "",
                items: [],
                footerNote: "",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.blankReceipt, .english):
            return ReceiptTemplateDocument(
                kind: .blankReceipt,
                title: "NEW NOTE",
                subtitle: "",
                items: [],
                footerNote: "",
                includeTimestamp: true,
                includeQRCode: false
            )

        case (.boardingPass, .german):
            return ReceiptTemplateDocument(
                kind: .boardingPass,
                title: "BORDKARTE",
                subtitle: "GP 408 | BER -> HND",
                items: [
                    ReceiptLineItem(label: "PASSAGIER", value: "ALEX MÜLLER"),
                    ReceiptLineItem(label: "FLUG", value: "GP 408"),
                    ReceiptLineItem(label: "GATE", value: "B12"),
                    ReceiptLineItem(label: "SITZ", value: "14A"),
                    ReceiptLineItem(label: "BOARDING", value: "10:15"),
                    ReceiptLineItem(label: "GRUPPE", value: "2")
                ],
                footerNote: "Gate schließt 15 Min. vor Abflug.",
                includeTimestamp: true,
                includeQRCode: true,
                qrPayload: "M1MUELLER/ALEX EGP408 BERHND 0408 358Y014A0012"
            )
        case (.boardingPass, .russian):
            return ReceiptTemplateDocument(
                kind: .boardingPass,
                title: "ПОСАДОЧНЫЙ ТАЛОН",
                subtitle: "GP 408 | SVO -> HND",
                items: [
                    ReceiptLineItem(label: "ПАССАЖИР", value: "АЛЕКСАНДР ИВАНОВ"),
                    ReceiptLineItem(label: "РЕЙС", value: "GP 408"),
                    ReceiptLineItem(label: "ВЫХОД", value: "B12"),
                    ReceiptLineItem(label: "МЕСТО", value: "14A"),
                    ReceiptLineItem(label: "ПОСАДКА", value: "10:15"),
                    ReceiptLineItem(label: "ГРУППА", value: "2")
                ],
                footerNote: "Посадка закрывается за 15 мин до вылета.",
                includeTimestamp: true,
                includeQRCode: true,
                qrPayload: "M1IVANOV/ALEXANDER EGP408 SVOHND 0408 358Y014A0012"
            )
        case (.boardingPass, .english):
            return ReceiptTemplateDocument(
                kind: .boardingPass,
                title: "BOARDING PASS",
                subtitle: "GP 408 | SFO -> HND",
                items: [
                    ReceiptLineItem(label: "PASSENGER", value: "ALEX RIVERA"),
                    ReceiptLineItem(label: "FLIGHT", value: "GP 408"),
                    ReceiptLineItem(label: "GATE", value: "B12"),
                    ReceiptLineItem(label: "SEAT", value: "14A"),
                    ReceiptLineItem(label: "BOARDING", value: "10:15"),
                    ReceiptLineItem(label: "GROUP", value: "2")
                ],
                footerNote: "Gate closes 15 min prior to departure.",
                includeTimestamp: true,
                includeQRCode: true,
                qrPayload: "M1RIVERA/ALEX EGP408 SFOHND 0408 358Y014A0012"
            )

        case (.pomodoroSprint, .german):
            return ReceiptTemplateDocument(
                kind: .pomodoroSprint,
                title: "POMODORO-SPRINT",
                subtitle: "4 x 25 Min. Fokus / 5 Min. Pause",
                items: [
                    ReceiptLineItem(label: "Runde 1: Plan & Skizze", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Runde 2: Hauptarbeit", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Runde 3: Feinschliff", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Runde 4: Prüfen & Abschluss", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Lange Pause & Wasser", value: "15m", isChecked: false)
                ],
                footerNote: "Handy weg. Eine Aufgabe nach der anderen.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.pomodoroSprint, .russian):
            return ReceiptTemplateDocument(
                kind: .pomodoroSprint,
                title: "ПОМОДОРО-СПРИНТ",
                subtitle: "4 x 25 мин фокус / 5 мин пауза",
                items: [
                    ReceiptLineItem(label: "Раунд 1: План и набросок", value: "25м", isChecked: false),
                    ReceiptLineItem(label: "Раунд 2: Основная работа", value: "25м", isChecked: false),
                    ReceiptLineItem(label: "Раунд 3: Доработка", value: "25м", isChecked: false),
                    ReceiptLineItem(label: "Раунд 4: Проверка и выпуск", value: "25м", isChecked: false),
                    ReceiptLineItem(label: "Длинный перерыв и вода", value: "15м", isChecked: false)
                ],
                footerNote: "Телефон в сторону. Только одна задача.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.pomodoroSprint, .english):
            return ReceiptTemplateDocument(
                kind: .pomodoroSprint,
                title: "POMODORO SPRINT",
                subtitle: "4 x 25m Focus / 5m Break",
                items: [
                    ReceiptLineItem(label: "Round 1: Plan & outline", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Round 2: Core build", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Round 3: Refine & polish", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Round 4: Verify & ship", value: "25m", isChecked: false),
                    ReceiptLineItem(label: "Long break & hydrate", value: "15m", isChecked: false)
                ],
                footerNote: "Phone away. One task at a time.",
                includeTimestamp: true,
                includeQRCode: false
            )

        case (.recipeCard, .german):
            return ReceiptTemplateDocument(
                kind: .recipeCard,
                title: "FILTERKAFFEE V60",
                subtitle: "1 Tasse | 3:00 Min.",
                items: [
                    ReceiptLineItem(label: "Kaffeebohnen (mittel-fein)", value: "18g"),
                    ReceiptLineItem(label: "Gefiltertes Wasser (93°C)", value: "300g"),
                    ReceiptLineItem(label: "V60-Papierfilter", value: "1 Stk"),
                    ReceiptLineItem(label: "1. Filter spülen & vorwärmen", value: "0:00"),
                    ReceiptLineItem(label: "2. Sanft aufquellen lassen", value: "45g"),
                    ReceiptLineItem(label: "3. Spiralförmig bis 1:30", value: "180g"),
                    ReceiptLineItem(label: "4. Rest aufgießen & ziehen", value: "300g")
                ],
                footerNote: "Verhältnis 1:16,7. Heiß genießen.",
                includeTimestamp: false,
                includeQRCode: false
            )
        case (.recipeCard, .russian):
            return ReceiptTemplateDocument(
                kind: .recipeCard,
                title: "ВОРОНКА V60",
                subtitle: "1 порция | 3:00 мин",
                items: [
                    ReceiptLineItem(label: "Кофе (средне-мелкий помол)", value: "18г"),
                    ReceiptLineItem(label: "Фильтрованная вода (93°C)", value: "300г"),
                    ReceiptLineItem(label: "Бумажный фильтр V60", value: "1 шт"),
                    ReceiptLineItem(label: "1. Смочить фильтр и прогреть", value: "0:00"),
                    ReceiptLineItem(label: "2. Предсмачивание", value: "45г"),
                    ReceiptLineItem(label: "3. Пролив по спирали до 1:30", value: "180г"),
                    ReceiptLineItem(label: "4. Финальный пролив", value: "300г")
                ],
                footerNote: "Пропорция 1:16,7. Приятного кофепития!",
                includeTimestamp: false,
                includeQRCode: false
            )
        case (.recipeCard, .english):
            return ReceiptTemplateDocument(
                kind: .recipeCard,
                title: "POUR-OVER COFFEE",
                subtitle: "1 Serving | 3:00 Brew",
                items: [
                    ReceiptLineItem(label: "Coffee beans (med-fine)", value: "18g"),
                    ReceiptLineItem(label: "Filtered water (93C)", value: "300g"),
                    ReceiptLineItem(label: "Paper V60 filter", value: "1 ea"),
                    ReceiptLineItem(label: "1. Rinse filter & preheat", value: "0:00"),
                    ReceiptLineItem(label: "2. Bloom gently", value: "45g"),
                    ReceiptLineItem(label: "3. Spiral pour to 1:30", value: "180g"),
                    ReceiptLineItem(label: "4. Final pour & drain", value: "300g")
                ],
                footerNote: "Ratio 1:16.7. Enjoy hot.",
                includeTimestamp: false,
                includeQRCode: false
            )

        case (.packingList, .german):
            return ReceiptTemplateDocument(
                kind: .packingList,
                title: "PACKLISTE",
                subtitle: "Wochenend-Handgepäck",
                items: [
                    ReceiptLineItem(label: "Reisepass & Geldbörse", value: "DOK", isChecked: false),
                    ReceiptLineItem(label: "Handy & USB-C-Kabel", value: "TECH", isChecked: false),
                    ReceiptLineItem(label: "Powerbank & Kopfhörer", value: "TECH", isChecked: false),
                    ReceiptLineItem(label: "2x T-Shirt, 1x Hoodie", value: "KLEID", isChecked: false),
                    ReceiptLineItem(label: "Socken & Unterwäsche", value: "KLEID", isChecked: false),
                    ReceiptLineItem(label: "Zahnbürste & Kulturbeutel", value: "PFLEGE", isChecked: false),
                    ReceiptLineItem(label: "Trinkflasche", value: "AUSR.", isChecked: false)
                ],
                footerNote: "Ladegeräte & Schlüssel prüfen.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.packingList, .russian):
            return ReceiptTemplateDocument(
                kind: .packingList,
                title: "СПИСОК ВЕЩЕЙ",
                subtitle: "Поездка на выходные",
                items: [
                    ReceiptLineItem(label: "Паспорт и кошелёк", value: "ДОК", isChecked: false),
                    ReceiptLineItem(label: "Телефон и кабель USB-C", value: "ТЕХ", isChecked: false),
                    ReceiptLineItem(label: "Пауэрбанк и наушники", value: "ТЕХ", isChecked: false),
                    ReceiptLineItem(label: "2 футболки, 1 худи", value: "ОДЕЖДА", isChecked: false),
                    ReceiptLineItem(label: "Носки и бельё", value: "ОДЕЖДА", isChecked: false),
                    ReceiptLineItem(label: "Зубная щётка и набор", value: "УХОД", isChecked: false),
                    ReceiptLineItem(label: "Бутылка для воды", value: "РАЗНОЕ", isChecked: false)
                ],
                footerNote: "Проверьте зарядки и ключи.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.packingList, .english):
            return ReceiptTemplateDocument(
                kind: .packingList,
                title: "PACKING LIST",
                subtitle: "Weekend Carry-On",
                items: [
                    ReceiptLineItem(label: "Passport & wallet", value: "DOCS", isChecked: false),
                    ReceiptLineItem(label: "Phone & USB-C cable", value: "TECH", isChecked: false),
                    ReceiptLineItem(label: "Power bank & earbuds", value: "TECH", isChecked: false),
                    ReceiptLineItem(label: "2x Tees, 1x Hoodie", value: "WEAR", isChecked: false),
                    ReceiptLineItem(label: "Socks & underwear", value: "WEAR", isChecked: false),
                    ReceiptLineItem(label: "Toothbrush & kit", value: "CARE", isChecked: false),
                    ReceiptLineItem(label: "Water bottle", value: "GEAR", isChecked: false)
                ],
                footerNote: "Double-check chargers & keys.",
                includeTimestamp: true,
                includeQRCode: false
            )

        case (.shippingLabel, .german):
            return ReceiptTemplateDocument(
                kind: .shippingLabel,
                title: "PRIORITÄTSPAKET",
                subtitle: "ZERBRECHLICH - VORSICHT",
                items: [
                    ReceiptLineItem(label: "VON", value: "GlassPrint Studio, Musterstr. 10"),
                    ReceiptLineItem(label: "AN", value: "Hannah Weber"),
                    ReceiptLineItem(label: "ADR", value: "Lindenallee 24, 3. OG"),
                    ReceiptLineItem(label: "STADT", value: "10115 Berlin"),
                    ReceiptLineItem(label: "GEWICHT", value: "1,4 kg"),
                    ReceiptLineItem(label: "TRACKING", value: "GP904827165DE")
                ],
                footerNote: "Vielen Dank für Ihre Sendung.",
                includeTimestamp: true,
                includeQRCode: true,
                qrPayload: "GP904827165DE"
            )
        case (.shippingLabel, .russian):
            return ReceiptTemplateDocument(
                kind: .shippingLabel,
                title: "ПРИОРИТЕТНАЯ ПОСЫЛКА",
                subtitle: "ХРУПКОЕ — ОСТОРОЖНО",
                items: [
                    ReceiptLineItem(label: "ОТ", value: "GlassPrint Студия, ул. Ленина 10"),
                    ReceiptLineItem(label: "КОМУ", value: "Анна Соколова"),
                    ReceiptLineItem(label: "АДРЕС", value: "пр. Мира 24, кв. 15"),
                    ReceiptLineItem(label: "ГОРОД", value: "Москва, 129110"),
                    ReceiptLineItem(label: "ВЕС", value: "1,4 кг"),
                    ReceiptLineItem(label: "ТРЕК", value: "GP904827165RU")
                ],
                footerNote: "Спасибо за отправку с нами!",
                includeTimestamp: true,
                includeQRCode: true,
                qrPayload: "GP904827165RU"
            )
        case (.shippingLabel, .english):
            return ReceiptTemplateDocument(
                kind: .shippingLabel,
                title: "PRIORITY PARCEL",
                subtitle: "FRAGILE - HANDLE WITH CARE",
                items: [
                    ReceiptLineItem(label: "FROM", value: "GlassPrint Studio, 100 Main St"),
                    ReceiptLineItem(label: "TO", value: "Taylor Morgan"),
                    ReceiptLineItem(label: "ADDR", value: "742 Evergreen Ter, Apt 4B"),
                    ReceiptLineItem(label: "CITY", value: "Portland, OR 97205"),
                    ReceiptLineItem(label: "WEIGHT", value: "1.4 kg"),
                    ReceiptLineItem(label: "TRACK", value: "GP904827165US")
                ],
                footerNote: "Thank you for shipping with us.",
                includeTimestamp: true,
                includeQRCode: true,
                qrPayload: "GP904827165US"
            )

        case (.habitTracker, .german):
            return ReceiptTemplateDocument(
                kind: .habitTracker,
                title: "WOCHENGEWOHNHEITEN",
                subtitle: "Jeden Tag abhaken",
                items: [
                    ReceiptLineItem(label: "8.000 Schritte gehen", value: ""),
                    ReceiptLineItem(label: "20 Seiten lesen", value: ""),
                    ReceiptLineItem(label: "2L Wasser trinken", value: ""),
                    ReceiptLineItem(label: "Kein spätes Koffein", value: ""),
                    ReceiptLineItem(label: "5 Min. Tagebuch", value: "")
                ],
                footerNote: "Kleine Schritte zahlen sich aus.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.habitTracker, .russian):
            return ReceiptTemplateDocument(
                kind: .habitTracker,
                title: "ПРИВЫЧКИ НЕДЕЛИ",
                subtitle: "Отмечайте каждый день",
                items: [
                    ReceiptLineItem(label: "Пройти 8 тыс. шагов", value: ""),
                    ReceiptLineItem(label: "Прочитать 20 страниц", value: ""),
                    ReceiptLineItem(label: "Выпить 2 л воды", value: ""),
                    ReceiptLineItem(label: "Без кофеина вечером", value: ""),
                    ReceiptLineItem(label: "Дневник 5 минут", value: "")
                ],
                footerNote: "Маленькие шаги дают большой результат.",
                includeTimestamp: true,
                includeQRCode: false
            )
        case (.habitTracker, .english):
            return ReceiptTemplateDocument(
                kind: .habitTracker,
                title: "WEEKLY HABITS",
                subtitle: "Mark each day complete",
                items: [
                    ReceiptLineItem(label: "Walk 8k steps", value: ""),
                    ReceiptLineItem(label: "Read 20 pages", value: ""),
                    ReceiptLineItem(label: "Drink 2L water", value: ""),
                    ReceiptLineItem(label: "No late caffeine", value: ""),
                    ReceiptLineItem(label: "Journal 5 min", value: "")
                ],
                footerNote: "Small wins compound daily.",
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
            let lang = settings.appLanguage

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

                builder.columns(
                    left: L10n.pick(en: "Network", de: "Netzwerk", ru: "Сеть", language: lang),
                    right: document.wifiSSID
                )
                let openText = L10n.pick(en: "(Open)", de: "(Offen)", ru: "(Открытая)", language: lang)
                let displayedPassword = document.wifiSecurity == .none ? openText : document.wifiPassword
                builder.columns(
                    left: L10n.pick(en: "Password", de: "Passwort", ru: "Пароль", language: lang),
                    right: displayedPassword
                )
                builder.columns(
                    left: L10n.pick(en: "Security", de: "Sicherheit", ru: "Защита", language: lang),
                    right: localizedWiFiSecurity(document.wifiSecurity, language: lang)
                )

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
                    builder.font(.fontB)
                    builder.line(L10n.pick(
                        en: "Scan with Camera to Join",
                        de: "Mit Kamera scannen",
                        ru: "Сканируйте камерой для входа",
                        language: lang
                    ))
                    builder.font(.fontA)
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

            case .boardingPass:
                if !title.isEmpty {
                    builder.alignment(.center)
                    builder.inverse(true)
                    builder.bold(true)
                    builder.textSize(width: .x1, height: .x2)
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
                builder.alignment(.left)
                builder.horizontalRule(character: "=")

                for item in document.items {
                    let upper = item.label.uppercased()
                    let emphasize = upper == "SEAT" || upper == "SITZ" || upper == "МЕСТО"
                        || upper == "GATE" || upper == "ВЫХОД"
                        || upper == "BOARDING" || upper == "ПОСАДКА"
                    builder.bold(emphasize)
                    if item.value.isEmpty {
                        builder.line(item.label)
                    } else {
                        builder.columns(left: item.label, right: item.value)
                    }
                    if emphasize {
                        builder.bold(false)
                    }
                }

                builder.horizontalRule(character: "-")
                if document.includeQRCode {
                    let trimmedPayload = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
                    let payload = trimmedPayload.isEmpty
                        ? "\(title)|\(subtitle)"
                        : trimmedPayload
                    if !payload.isEmpty {
                        builder.alignment(.center)
                        builder.feed(lines: 1)
                        builder.qrCode(payload, moduleSize: 5, errorCorrection: .medium)
                        builder.feed(lines: 1)
                    }
                }
                if document.includeTimestamp {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(formatTimestamp(now))
                    builder.font(.fontA)
                }
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(footer)
                    builder.font(.fontA)
                }

            case .pomodoroSprint:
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
                builder.line(L10n.pick(
                    en: "Completed: ____ / \(document.items.count)",
                    de: "Erledigt: ____ / \(document.items.count)",
                    ru: "Выполнено: ____ / \(document.items.count)",
                    language: lang
                ))
                appendOptionalQR(document: document, builder: &builder)
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.line(footer)
                }

            case .recipeCard:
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

                var startedMethodSection = false
                if let first = document.items.first, !isNumberedStep(first.label) {
                    builder.bold(true)
                    builder.line(L10n.pick(
                        en: "INGREDIENTS",
                        de: "ZUTATEN",
                        ru: "ИНГРЕДИЕНТЫ",
                        language: lang
                    ))
                    builder.bold(false)
                }

                for item in document.items {
                    if !startedMethodSection && isNumberedStep(item.label) {
                        startedMethodSection = true
                        builder.horizontalRule(character: "-")
                        builder.bold(true)
                        builder.line(L10n.pick(
                            en: "METHOD",
                            de: "ZUBEREITUNG",
                            ru: "ПРИГОТОВЛЕНИЕ",
                            language: lang
                        ))
                        builder.bold(false)
                    }
                    if item.value.isEmpty {
                        builder.line(item.label)
                    } else {
                        builder.columns(left: item.label, right: item.value)
                    }
                }

                builder.horizontalRule(character: "=")
                appendOptionalQR(document: document, builder: &builder)
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.line(footer)
                }

            case .packingList:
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

                var groupOrder: [String] = []
                var groupedItems: [String: [ReceiptLineItem]] = [:]
                let defaultGroup = L10n.pick(
                    en: "GENERAL",
                    de: "ALLGEMEIN",
                    ru: "ОБЩЕЕ",
                    language: lang
                )
                for item in document.items {
                    let rawGroup = item.value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    let group = rawGroup.isEmpty ? defaultGroup : rawGroup
                    if groupedItems[group] == nil {
                        groupOrder.append(group)
                        groupedItems[group] = []
                    }
                    groupedItems[group]?.append(item)
                }

                for (index, group) in groupOrder.enumerated() {
                    if index > 0 {
                        builder.horizontalRule(character: "-")
                    }
                    builder.bold(true)
                    builder.line("[ \(group) ]")
                    builder.bold(false)
                    for item in groupedItems[group] ?? [] {
                        let marker = item.isChecked ? "[x]" : "[ ]"
                        builder.line("\(marker) \(item.label)")
                    }
                }

                builder.horizontalRule(character: "=")
                appendOptionalQR(document: document, builder: &builder)
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.line(footer)
                }

            case .shippingLabel:
                builder.alignment(.left)
                builder.horizontalRule(character: "=")
                if !title.isEmpty {
                    builder.alignment(.center)
                    builder.inverse(true)
                    builder.bold(true)
                    builder.textSize(width: .x1, height: .x2)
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
                builder.alignment(.left)
                builder.horizontalRule(character: "=")

                let fromKeys: Set<String> = ["FROM", "VON", "ОТ"]
                let toPrimaryKeys: Set<String> = ["TO", "AN", "КОМУ"]
                let toKeys: Set<String> = ["TO", "AN", "КОМУ", "ADDR", "ADR", "АДРЕС", "CITY", "STADT", "ГОРОД"]
                let trackKeys: Set<String> = ["TRACK", "TRACKING", "ТРЕК"]

                let fromItems = document.items.filter { fromKeys.contains($0.label.uppercased()) }
                let toItems = document.items.filter { toKeys.contains($0.label.uppercased()) }
                let metaItems = document.items.filter {
                    let upper = $0.label.uppercased()
                    return !fromKeys.contains(upper) && !toKeys.contains(upper)
                }

                if !fromItems.isEmpty {
                    builder.font(.fontB)
                    builder.bold(true)
                    builder.line(L10n.pick(
                        en: "FROM:",
                        de: "ABSENDER:",
                        ru: "ОТ КОГО:",
                        language: lang
                    ))
                    builder.bold(false)
                    for item in fromItems {
                        builder.line(item.value.isEmpty ? item.label : item.value)
                    }
                    builder.font(.fontA)
                    builder.horizontalRule(character: "-")
                }

                if !toItems.isEmpty {
                    builder.bold(true)
                    builder.line(L10n.pick(
                        en: "SHIP TO:",
                        de: "EMPFÄNGER:",
                        ru: "ПОЛУЧАТЕЛЬ:",
                        language: lang
                    ))
                    for item in toItems {
                        let content = item.value.isEmpty ? item.label : item.value
                        if toPrimaryKeys.contains(item.label.uppercased()) {
                            builder.textSize(width: .x1, height: .x2)
                            builder.line(content)
                            builder.textSize(width: .x1, height: .x1)
                        } else {
                            builder.line(content)
                        }
                    }
                    builder.bold(false)
                    builder.horizontalRule(character: "-")
                }

                for item in metaItems {
                    if item.value.isEmpty {
                        builder.line(item.label)
                    } else {
                        builder.columns(left: item.label, right: item.value)
                    }
                }

                let trackItem = document.items.first { trackKeys.contains($0.label.uppercased()) }?.value
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedQR = document.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
                let trackingCode = !trimmedQR.isEmpty ? trimmedQR : (trackItem ?? "")

                if document.includeQRCode && !trackingCode.isEmpty {
                    builder.horizontalRule(character: "-")
                    builder.alignment(.center)
                    builder.feed(lines: 1)
                    builder.qrCode(trackingCode, moduleSize: 5, errorCorrection: .medium)
                    if isPrintableASCII(trackingCode) {
                        builder.feed(lines: 1)
                        try? builder.barcode(
                            trackingCode,
                            symbology: .code128,
                            height: 64,
                            moduleWidth: 2,
                            hriPosition: .below
                        )
                    }
                    builder.feed(lines: 1)
                }

                builder.alignment(.left)
                builder.horizontalRule(character: "=")
                if document.includeTimestamp {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(formatTimestamp(now))
                    builder.font(.fontA)
                }
                if !footer.isEmpty {
                    builder.alignment(.center)
                    builder.font(.fontB)
                    builder.line(footer)
                    builder.font(.fontA)
                }

            case .habitTracker:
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

                let weekHeader = L10n.pick(
                    en: " M  T  W  T  F  S  S ",
                    de: "MO DI MI DO FR SA SO ",
                    ru: "ПН ВТ СР ЧТ ПТ СБ ВС ",
                    language: lang
                )
                let weekBoxes = "[ ][ ][ ][ ][ ][ ][ ]"
                let maxInlineLabelWidth = max(0, settings.paperWidth.charactersPerLineFontA - weekBoxes.count - 1)

                builder.bold(true)
                builder.columns(
                    left: L10n.pick(en: "HABIT", de: "GEWOHNHEIT", ru: "ПРИВЫЧКА", language: lang),
                    right: weekHeader
                )
                builder.bold(false)
                builder.horizontalRule(character: "-")

                for item in document.items {
                    if maxInlineLabelWidth >= 18 && item.label.count <= maxInlineLabelWidth {
                        builder.columns(left: item.label, right: weekBoxes)
                    } else {
                        builder.bold(true)
                        builder.line(item.label)
                        builder.bold(false)
                        builder.columns(left: "", right: weekBoxes)
                    }
                }

                builder.horizontalRule(character: "-")
                appendOptionalQR(document: document, builder: &builder)
                if !footer.isEmpty {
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
                let label = L10n.pick(
                    en: "Printed",
                    de: "Gedruckt",
                    ru: "Печать",
                    language: settings.appLanguage
                )
                builder.line("\(label): \(formatTimestamp(now))")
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

    public static func buildDrawingESCPOS(
        bitmap: MonochromeBitmap,
        title: String,
        settings: PrinterSettings
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)
            builder.alignment(.center)

            let lang = settings.appLanguage
            let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty {
                builder.bold(true)
                builder.textSize(width: .x1, height: .x2)
                builder.line(trimmedTitle)
                builder.textSize(width: .x1, height: .x1)
                builder.bold(false)
                builder.alignment(.left)
                builder.horizontalRule(character: "-")
                builder.alignment(.center)
            }

            builder.rasterImage(bitmap, mode: .normal, maxBandHeight: 256)
            builder.feed(lines: 1)
            builder.font(.fontB)
            builder.line(L10n.pick(
                en: "GLASSPRINT SKETCH",
                de: "GLASSPRINT SKIZZE",
                ru: "GLASSPRINT РИСУНОК",
                language: lang
            ))
            builder.font(.fontA)
            finalize(&builder, settings: settings)
        }
    }

    public static func buildPhotoboothESCPOS(
        bitmap: MonochromeBitmap,
        settings: PrinterSettings
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)
            builder.alignment(.center)
            builder.rasterImage(bitmap, mode: .normal, maxBandHeight: 256)
            builder.feed(lines: 1)
            builder.font(.fontB)
            builder.line(L10n.pick(
                en: "GLASSPRINT PHOTOBOOTH",
                de: "GLASSPRINT FOTOBOX",
                ru: "GLASSPRINT ФОТОБУДКА",
                language: settings.appLanguage
            ))
            builder.font(.fontA)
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
            let lang = settings.appLanguage

            builder.alignment(.center)
            builder.inverse(true)
            builder.bold(true)
            builder.textSize(width: .x2, height: .x2)
            builder.line(" GLASSPRINT ")
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)
            builder.inverse(false)
            builder.line(L10n.pick(
                en: "Diagnostic Test Slip",
                de: "Diagnose-Testbon",
                ru: "Диагностический тест",
                language: lang
            ))
            builder.alignment(.left)
            builder.horizontalRule(character: "=")

            builder.columns(
                left: L10n.pick(en: "Printer", de: "Drucker", ru: "Принтер", language: lang),
                right: printerName
            )
            builder.columns(
                left: L10n.pick(en: "Endpoint", de: "Ziel", ru: "Подключение", language: lang),
                right: endpointSummary
            )
            builder.columns(
                left: L10n.pick(en: "Paper", de: "Papier", ru: "Бумага", language: lang),
                right: settings.paperWidth.displayName(for: lang)
            )
            builder.columns(
                left: L10n.pick(en: "Columns A/B", de: "Spalten A/B", ru: "Символов A/B", language: lang),
                right: "\(settings.paperWidth.charactersPerLineFontA)/\(settings.paperWidth.charactersPerLineFontB)"
            )
            builder.columns(
                left: L10n.pick(en: "Language", de: "Sprache", ru: "Язык", language: lang),
                right: lang.nativeDisplayName
            )
            builder.columns(
                left: L10n.pick(en: "Code Page", de: "Codepage", ru: "Кодировка", language: lang),
                right: settings.codePage.displayName(for: lang)
            )
            let offText = L10n.pick(en: "Off", de: "Aus", ru: "Выкл.", language: lang)
            builder.columns(
                left: L10n.pick(en: "Auto Cut", de: "Auto-Schnitt", ru: "Автоотрез", language: lang),
                right: settings.autoCut ? settings.cutMode.displayName(for: lang) : offText
            )
            builder.columns(
                left: L10n.pick(en: "Dithering", de: "Rasterung", ru: "Дизеринг", language: lang),
                right: settings.defaultDithering.displayName(for: lang)
            )
            builder.columns(
                left: L10n.pick(en: "Darkness", de: "Schwärzung", ru: "Плотность", language: lang),
                right: settings.printDarkness.displayName(for: lang)
            )
            builder.columns(
                left: L10n.pick(en: "Density Hint", de: "Dichtehinweis", ru: "Интенсивность", language: lang),
                right: "\(settings.printDensityHint)%"
            )
            builder.columns(
                left: L10n.pick(en: "Timestamp", de: "Zeitstempel", ru: "Дата и время", language: lang),
                right: formatTimestamp(now)
            )

            builder.horizontalRule(character: "-")
            builder.line(L10n.pick(
                en: "Font A Normal",
                de: "Schrift A Normal",
                ru: "Шрифт A обычный",
                language: lang
            ))
            builder.bold(true)
            builder.line(L10n.pick(
                en: "Font A Bold",
                de: "Schrift A Fett",
                ru: "Шрифт A жирный",
                language: lang
            ))
            builder.bold(false)
            builder.underline(.single)
            builder.line(L10n.pick(
                en: "Font A Underline",
                de: "Schrift A Unterstrichen",
                ru: "Шрифт A подчёркнутый",
                language: lang
            ))
            builder.underline(.none)
            builder.font(.fontB)
            builder.line(L10n.pick(
                en: "Font B Compact Text Sample",
                de: "Schrift B Kompaktbeispiel",
                ru: "Шрифт B компактный текст",
                language: lang
            ))
            builder.font(.fontA)

            builder.alignment(.left)
            builder.line(L10n.pick(en: "Left", de: "Links", ru: "Слева", language: lang))
            builder.alignment(.center)
            builder.line(L10n.pick(en: "Center", de: "Zentriert", ru: "По центру", language: lang))
            builder.alignment(.right)
            builder.line(L10n.pick(en: "Right", de: "Rechts", ru: "Справа", language: lang))

            builder.alignment(.left)
            builder.horizontalRule(character: "-")
            builder.alignment(.center)
            builder.feed(lines: 1)
            builder.qrCode("GLASSPRINT|\(settings.paperWidth.rawValue)|OK", moduleSize: 5, errorCorrection: .medium)
            builder.feed(lines: 1)
            builder.font(.fontB)
            builder.line(L10n.pick(
                en: "If this slip is crisp, printing works.",
                de: "Wenn dieser Bon scharf ist, funktioniert der Druck.",
                ru: "Если этот чек чёткий, печать работает.",
                language: lang
            ))
            builder.line(L10n.pick(
                en: "GlassPrint | Made by StarGlower",
                de: "GlassPrint | Erstellt von StarGlower",
                ru: "GlassPrint | Создано StarGlower",
                language: lang
            ))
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

    private static func localizedWiFiSecurity(_ security: WiFiSecurityType, language: AppLanguage) -> String {
        switch security {
        case .wpa:
            "WPA/WPA2/WPA3"
        case .wep:
            "WEP"
        case .none:
            L10n.pick(
                en: "Open (No Password)",
                de: "Offen (ohne Passwort)",
                ru: "Открытая (без пароля)",
                language: language
            )
        }
    }

    private static func formatTimestamp(_ date: Date) -> String {
        let components = Calendar(identifier: .gregorian).dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: date
        )
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        return "\(pad4(year))-\(pad2(month))-\(pad2(day)) \(pad2(hour)):\(pad2(minute))"
    }

    private static func pad2(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }

    private static func pad4(_ value: Int) -> String {
        if value < 10 { return "000\(value)" }
        if value < 100 { return "00\(value)" }
        if value < 1000 { return "0\(value)" }
        return "\(value)"
    }

    private static func isNumberedStep(_ label: String) -> Bool {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first, first.isNumber else { return false }
        return trimmed.contains(". ")
    }

    private static func isPrintableASCII(_ text: String) -> Bool {
        !text.isEmpty && text.utf8.allSatisfy { $0 >= 0x20 && $0 <= 0x7E }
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
