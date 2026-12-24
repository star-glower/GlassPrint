import Foundation

public enum RealTimeStatusRequest: UInt8, CaseIterable, Sendable {
    case printerStatus = 1
    case offlineCause = 2
    case errorCause = 3
    case paperSensor = 4

    public var commandBytes: [UInt8] {
        [ESCPOSControlByte.dle, ESCPOSControlByte.eot, rawValue]
    }

    public var commandData: Data {
        Data(commandBytes)
    }
}

public enum HealthSeverity: String, Codable, Sendable {
    case good
    case warning
    case critical
    case neutral
}

public enum PrinterHealthBadge: String, Codable, CaseIterable, Sendable, Identifiable {
    case online
    case paperNearEnd
    case paperOut
    case coverOpen
    case error
    case offline
    case disconnected

    public var id: String { rawValue }

    public var displayTitle: String {
        displayTitle(for: .english)
    }

    public func displayTitle(for language: AppLanguage) -> String {
        switch self {
        case .online:
            switch language {
            case .english: "Online"
            case .german: "Online"
            case .russian: "В сети"
            }
        case .paperNearEnd:
            switch language {
            case .english: "Paper Low"
            case .german: "Wenig Papier"
            case .russian: "Мало бумаги"
            }
        case .paperOut:
            switch language {
            case .english: "Paper Out"
            case .german: "Kein Papier"
            case .russian: "Нет бумаги"
            }
        case .coverOpen:
            switch language {
            case .english: "Cover Open"
            case .german: "Deckel offen"
            case .russian: "Крышка открыта"
            }
        case .error:
            switch language {
            case .english: "Error"
            case .german: "Fehler"
            case .russian: "Ошибка"
            }
        case .offline:
            switch language {
            case .english: "Offline"
            case .german: "Offline"
            case .russian: "Не в сети"
            }
        case .disconnected:
            switch language {
            case .english: "Disconnected"
            case .german: "Getrennt"
            case .russian: "Отключено"
            }
        }
    }

    public var severity: HealthSeverity {
        switch self {
        case .online: .good
        case .paperNearEnd: .warning
        case .paperOut: .critical
        case .coverOpen: .critical
        case .error: .critical
        case .offline: .warning
        case .disconnected: .neutral
        }
    }
}

public struct PrinterHealthStatus: Sendable, Equatable, Codable {
    public let isOnline: Bool
    public let isDrawerPinHigh: Bool
    public let isCoverOpen: Bool
    public let isFeedButtonPressed: Bool
    public let isStoppedForPaperEnd: Bool
    public let isErrorFlagSet: Bool
    public let hasCutterError: Bool
    public let hasUnrecoverableError: Bool
    public let hasAutoRecoverableError: Bool
    public let isPaperNearEnd: Bool
    public let isPaperOut: Bool
    public let rawBytes: [UInt8]
    public let timestamp: Date
    public let badge: PrinterHealthBadge
    public let summaryMessage: String

    public init(
        isOnline: Bool,
        isDrawerPinHigh: Bool,
        isCoverOpen: Bool,
        isFeedButtonPressed: Bool,
        isStoppedForPaperEnd: Bool,
        isErrorFlagSet: Bool,
        hasCutterError: Bool,
        hasUnrecoverableError: Bool,
        hasAutoRecoverableError: Bool,
        isPaperNearEnd: Bool,
        isPaperOut: Bool,
        rawBytes: [UInt8],
        timestamp: Date,
        badge: PrinterHealthBadge,
        summaryMessage: String
    ) {
        self.isOnline = isOnline
        self.isDrawerPinHigh = isDrawerPinHigh
        self.isCoverOpen = isCoverOpen
        self.isFeedButtonPressed = isFeedButtonPressed
        self.isStoppedForPaperEnd = isStoppedForPaperEnd
        self.isErrorFlagSet = isErrorFlagSet
        self.hasCutterError = hasCutterError
        self.hasUnrecoverableError = hasUnrecoverableError
        self.hasAutoRecoverableError = hasAutoRecoverableError
        self.isPaperNearEnd = isPaperNearEnd
        self.isPaperOut = isPaperOut
        self.rawBytes = rawBytes
        self.timestamp = timestamp
        self.badge = badge
        self.summaryMessage = summaryMessage
    }

    public func summaryMessage(for language: AppLanguage) -> String {
        ESCPOSStatusParser.buildSummaryMessage(
            badge: badge,
            isCoverOpen: isCoverOpen,
            isPaperOut: isPaperOut,
            isStoppedForPaperEnd: isStoppedForPaperEnd,
            hasCutterError: hasCutterError,
            hasUnrecoverableError: hasUnrecoverableError,
            hasAutoRecoverableError: hasAutoRecoverableError,
            isErrorFlagSet: isErrorFlagSet,
            isPaperNearEnd: isPaperNearEnd,
            isFeedButtonPressed: isFeedButtonPressed,
            language: language
        )
    }

    public static let disconnected = PrinterHealthStatus(
        isOnline: false,
        isDrawerPinHigh: false,
        isCoverOpen: false,
        isFeedButtonPressed: false,
        isStoppedForPaperEnd: false,
        isErrorFlagSet: false,
        hasCutterError: false,
        hasUnrecoverableError: false,
        hasAutoRecoverableError: false,
        isPaperNearEnd: false,
        isPaperOut: false,
        rawBytes: [],
        timestamp: Date(timeIntervalSince1970: 0),
        badge: .disconnected,
        summaryMessage: "Printer is disconnected."
    )

    public static func simulated(_ badge: PrinterHealthBadge) -> PrinterHealthStatus {
        let now = Date()
        switch badge {
        case .online:
            return ESCPOSStatusParser.parse(
                printerByte: 0x12,
                offlineByte: 0x12,
                errorByte: 0x12,
                paperByte: 0x12,
                timestamp: now
            ) ?? .disconnected
        case .paperNearEnd:
            return ESCPOSStatusParser.parse(
                printerByte: 0x12,
                offlineByte: 0x12,
                errorByte: 0x12,
                paperByte: 0x1E,
                timestamp: now
            ) ?? .disconnected
        case .paperOut:
            return ESCPOSStatusParser.parse(
                printerByte: 0x1A,
                offlineByte: 0x32,
                errorByte: 0x12,
                paperByte: 0x72,
                timestamp: now
            ) ?? .disconnected
        case .coverOpen:
            return ESCPOSStatusParser.parse(
                printerByte: 0x1A,
                offlineByte: 0x16,
                errorByte: 0x12,
                paperByte: 0x12,
                timestamp: now
            ) ?? .disconnected
        case .error:
            return ESCPOSStatusParser.parse(
                printerByte: 0x1A,
                offlineByte: 0x52,
                errorByte: 0x1A,
                paperByte: 0x12,
                timestamp: now
            ) ?? .disconnected
        case .offline:
            return ESCPOSStatusParser.parse(
                printerByte: 0x1A,
                offlineByte: 0x12,
                errorByte: 0x12,
                paperByte: 0x12,
                timestamp: now
            ) ?? .disconnected
        case .disconnected:
            return .disconnected
        }
    }
}

public enum ESCPOSStatusParser {
    /// Checks Epson ESC/POS real-time status fixed bits: bit7=0, bit4=1, bit1=1, bit0=0 (`0x12` under mask `0x93`).
    public static func isValidStatusByte(_ byte: UInt8) -> Bool {
        (byte & 0x93) == 0x12
    }

    public static func parse(
        printerByte: UInt8,
        offlineByte: UInt8,
        errorByte: UInt8,
        paperByte: UInt8,
        timestamp: Date = Date()
    ) -> PrinterHealthStatus? {
        guard isValidStatusByte(printerByte),
              isValidStatusByte(offlineByte),
              isValidStatusByte(errorByte),
              isValidStatusByte(paperByte) else {
            return nil
        }

        // DLE EOT 1 — Printer status
        let isDrawerPinHigh = (printerByte & 0x04) != 0
        let isOnline = (printerByte & 0x08) == 0

        // DLE EOT 2 — Offline cause status
        let isCoverOpen = (offlineByte & 0x04) != 0
        let isFeedButtonPressed = (offlineByte & 0x08) != 0
        let isStoppedForPaperEnd = (offlineByte & 0x20) != 0
        let isErrorFlagSet = (offlineByte & 0x40) != 0

        // DLE EOT 3 — Error cause status
        let hasCutterError = (errorByte & 0x08) != 0
        let hasUnrecoverableError = (errorByte & 0x20) != 0
        let hasAutoRecoverableError = (errorByte & 0x40) != 0

        // DLE EOT 4 — Continuous paper sensor status
        let isPaperNearEnd = (paperByte & 0x0C) == 0x0C
        let isPaperOut = (paperByte & 0x60) == 0x60

        let hasAnyError = hasCutterError || hasUnrecoverableError || hasAutoRecoverableError || isErrorFlagSet

        let badge: PrinterHealthBadge
        if isCoverOpen {
            badge = .coverOpen
        } else if isPaperOut || isStoppedForPaperEnd {
            badge = .paperOut
        } else if hasAnyError {
            badge = .error
        } else if !isOnline {
            badge = .offline
        } else if isPaperNearEnd {
            badge = .paperNearEnd
        } else {
            badge = .online
        }

        let summaryMessage = buildSummaryMessage(
            badge: badge,
            isCoverOpen: isCoverOpen,
            isPaperOut: isPaperOut,
            isStoppedForPaperEnd: isStoppedForPaperEnd,
            hasCutterError: hasCutterError,
            hasUnrecoverableError: hasUnrecoverableError,
            hasAutoRecoverableError: hasAutoRecoverableError,
            isErrorFlagSet: isErrorFlagSet,
            isPaperNearEnd: isPaperNearEnd,
            isFeedButtonPressed: isFeedButtonPressed
        )

        return PrinterHealthStatus(
            isOnline: isOnline,
            isDrawerPinHigh: isDrawerPinHigh,
            isCoverOpen: isCoverOpen,
            isFeedButtonPressed: isFeedButtonPressed,
            isStoppedForPaperEnd: isStoppedForPaperEnd,
            isErrorFlagSet: isErrorFlagSet,
            hasCutterError: hasCutterError,
            hasUnrecoverableError: hasUnrecoverableError,
            hasAutoRecoverableError: hasAutoRecoverableError,
            isPaperNearEnd: isPaperNearEnd,
            isPaperOut: isPaperOut,
            rawBytes: [printerByte, offlineByte, errorByte, paperByte],
            timestamp: timestamp,
            badge: badge,
            summaryMessage: summaryMessage
        )
    }

    fileprivate static func buildSummaryMessage(
        badge: PrinterHealthBadge,
        isCoverOpen: Bool,
        isPaperOut: Bool,
        isStoppedForPaperEnd: Bool,
        hasCutterError: Bool,
        hasUnrecoverableError: Bool,
        hasAutoRecoverableError: Bool,
        isErrorFlagSet: Bool,
        isPaperNearEnd: Bool,
        isFeedButtonPressed: Bool,
        language: AppLanguage = .english
    ) -> String {
        var issues: [String] = []
        if isCoverOpen {
            issues.append(L10n.pick(
                en: "Roll cover is open",
                de: "Papierdeckel ist offen",
                ru: "Крышка отсека бумаги открыта",
                language: language
            ))
        }
        if isPaperOut || isStoppedForPaperEnd {
            issues.append(L10n.pick(
                en: "Paper roll is empty",
                de: "Papierrolle ist leer",
                ru: "Рулон бумаги закончился",
                language: language
            ))
        }
        if hasCutterError {
            issues.append(L10n.pick(
                en: "Auto-cutter error",
                de: "Fehler am Papierschneider",
                ru: "Ошибка автоотрезчика",
                language: language
            ))
        }
        if hasUnrecoverableError {
            issues.append(L10n.pick(
                en: "Unrecoverable hardware error",
                de: "Schwerwiegender Hardwarefehler",
                ru: "Неустранимая аппаратная ошибка",
                language: language
            ))
        }
        if hasAutoRecoverableError {
            issues.append(L10n.pick(
                en: "Auto-recoverable printer error",
                de: "Automatisch behebbarer Druckerfehler",
                ru: "Автоматически устранимая ошибка принтера",
                language: language
            ))
        }
        if isErrorFlagSet && !hasCutterError && !hasUnrecoverableError && !hasAutoRecoverableError {
            issues.append(L10n.pick(
                en: "Printer error reported",
                de: "Druckerfehler gemeldet",
                ru: "Зафиксирована ошибка принтера",
                language: language
            ))
        }
        if isPaperNearEnd {
            issues.append(L10n.pick(
                en: "Paper is running low",
                de: "Papier geht zur Neige",
                ru: "Бумага скоро закончится",
                language: language
            ))
        }
        if isFeedButtonPressed {
            issues.append(L10n.pick(
                en: "Feed button is pressed",
                de: "Vorschubtaste wird gedrückt",
                ru: "Нажата кнопка подачи бумаги",
                language: language
            ))
        }

        if !issues.isEmpty {
            return issues.joined(separator: "; ") + "."
        }

        switch badge {
        case .online:
            return L10n.pick(
                en: "Ready to print.",
                de: "Druckbereit.",
                ru: "Готов к печати.",
                language: language
            )
        case .offline:
            return L10n.pick(
                en: "Printer is offline.",
                de: "Drucker ist offline.",
                ru: "Принтер не в сети.",
                language: language
            )
        case .disconnected:
            return L10n.pick(
                en: "Printer is disconnected.",
                de: "Drucker ist getrennt.",
                ru: "Принтер отключён.",
                language: language
            )
        case .coverOpen:
            return L10n.pick(
                en: "Roll cover is open.",
                de: "Papierdeckel ist offen.",
                ru: "Крышка отсека бумаги открыта.",
                language: language
            )
        case .paperOut:
            return L10n.pick(
                en: "Paper roll is empty.",
                de: "Papierrolle ist leer.",
                ru: "Рулон бумаги закончился.",
                language: language
            )
        case .paperNearEnd:
            return L10n.pick(
                en: "Paper is running low.",
                de: "Papier geht zur Neige.",
                ru: "Бумага скоро закончится.",
                language: language
            )
        case .error:
            return L10n.pick(
                en: "Printer error reported.",
                de: "Druckerfehler gemeldet.",
                ru: "Зафиксирована ошибка принтера.",
                language: language
            )
        }
    }
}
