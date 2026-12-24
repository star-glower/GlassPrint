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
        switch self {
        case .dailyTodo, .pomodoroSprint, .habitTracker, .blankReceipt:
            "Productivity"
        case .kitchenTicket, .wifiGuestCard:
            "Hospitality"
        case .shippingLabel:
            "Labels"
        case .boardingPass, .recipeCard, .packingList:
            "Lifestyle"
        }
    }

    public var title: String {
        switch self {
        case .dailyTodo: "Daily To-Do"
        case .kitchenTicket: "Kitchen Ticket"
        case .wifiGuestCard: "Wi-Fi Guest Card"
        case .blankReceipt: "Blank Receipt"
        case .boardingPass: "Boarding Pass"
        case .pomodoroSprint: "Pomodoro Sprint"
        case .recipeCard: "Recipe Card"
        case .packingList: "Packing List"
        case .shippingLabel: "Shipping Label"
        case .habitTracker: "Habit Tracker"
        }
    }

    public var subtitle: String {
        switch self {
        case .dailyTodo: "Tear-off desk checklist"
        case .kitchenTicket: "Bold order & prep slip"
        case .wifiGuestCard: "Scannable network login"
        case .blankReceipt: "Start from a clean roll"
        case .boardingPass: "Flight, gate & QR pass"
        case .pomodoroSprint: "25m deep-focus rounds"
        case .recipeCard: "Ingredients & prep steps"
        case .packingList: "Grouped travel checklist"
        case .shippingLabel: "TO/FROM box & tracking"
        case .habitTracker: "Weekly M–S check grid"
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
        case .boardingPass:
            ReceiptTemplateDocument(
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
        case .pomodoroSprint:
            ReceiptTemplateDocument(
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
        case .recipeCard:
            ReceiptTemplateDocument(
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
        case .packingList:
            ReceiptTemplateDocument(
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
        case .shippingLabel:
            ReceiptTemplateDocument(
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
        case .habitTracker:
            ReceiptTemplateDocument(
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
                    let emphasize = upper == "SEAT" || upper == "GATE" || upper == "BOARDING"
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
                builder.line("Completed: ____ / \(document.items.count)")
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
                    builder.line("INGREDIENTS")
                    builder.bold(false)
                }

                for item in document.items {
                    if !startedMethodSection && isNumberedStep(item.label) {
                        startedMethodSection = true
                        builder.horizontalRule(character: "-")
                        builder.bold(true)
                        builder.line("METHOD")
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
                for item in document.items {
                    let rawGroup = item.value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    let group = rawGroup.isEmpty ? "GENERAL" : rawGroup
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

                let fromItems = document.items.filter { $0.label.uppercased() == "FROM" }
                let toItems = document.items.filter {
                    let upper = $0.label.uppercased()
                    return upper == "TO" || upper == "ADDR" || upper == "CITY"
                }
                let metaItems = document.items.filter {
                    let upper = $0.label.uppercased()
                    return upper != "FROM" && upper != "TO" && upper != "ADDR" && upper != "CITY"
                }

                if !fromItems.isEmpty {
                    builder.font(.fontB)
                    builder.bold(true)
                    builder.line("FROM:")
                    builder.bold(false)
                    for item in fromItems {
                        builder.line(item.value.isEmpty ? item.label : item.value)
                    }
                    builder.font(.fontA)
                    builder.horizontalRule(character: "-")
                }

                if !toItems.isEmpty {
                    builder.bold(true)
                    builder.line("SHIP TO:")
                    for item in toItems {
                        let content = item.value.isEmpty ? item.label : item.value
                        if item.label.uppercased() == "TO" {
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

                let trackItem = document.items.first { $0.label.uppercased() == "TRACK" }?.value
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

                let weekHeader = " M  T  W  T  F  S  S "
                let weekBoxes = "[ ][ ][ ][ ][ ][ ][ ]"
                let maxInlineLabelWidth = max(0, settings.paperWidth.charactersPerLineFontA - weekBoxes.count - 1)

                builder.bold(true)
                builder.columns(left: "HABIT", right: weekHeader)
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

    public static func buildDrawingESCPOS(
        bitmap: MonochromeBitmap,
        title: String,
        settings: PrinterSettings
    ) -> Data {
        ESCPOSBuilder.build(paperWidth: settings.paperWidth) { builder in
            configureHeader(&builder, settings: settings)
            builder.alignment(.center)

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
            builder.line("GLASSPRINT PHOTOBOOTH")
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
