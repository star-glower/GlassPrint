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
        switch self {
        case .online: "Online"
        case .paperNearEnd: "Paper Low"
        case .paperOut: "Paper Out"
        case .coverOpen: "Cover Open"
        case .error: "Error"
        case .offline: "Offline"
        case .disconnected: "Disconnected"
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

    private static func buildSummaryMessage(
        badge: PrinterHealthBadge,
        isCoverOpen: Bool,
        isPaperOut: Bool,
        isStoppedForPaperEnd: Bool,
        hasCutterError: Bool,
        hasUnrecoverableError: Bool,
        hasAutoRecoverableError: Bool,
        isErrorFlagSet: Bool,
        isPaperNearEnd: Bool,
        isFeedButtonPressed: Bool
    ) -> String {
        var issues: [String] = []
        if isCoverOpen {
            issues.append("Roll cover is open")
        }
        if isPaperOut || isStoppedForPaperEnd {
            issues.append("Paper roll is empty")
        }
        if hasCutterError {
            issues.append("Auto-cutter error")
        }
        if hasUnrecoverableError {
            issues.append("Unrecoverable hardware error")
        }
        if hasAutoRecoverableError {
            issues.append("Auto-recoverable printer error")
        }
        if isErrorFlagSet && !hasCutterError && !hasUnrecoverableError && !hasAutoRecoverableError {
            issues.append("Printer error reported")
        }
        if isPaperNearEnd {
            issues.append("Paper is running low")
        }
        if isFeedButtonPressed {
            issues.append("Feed button is pressed")
        }

        if !issues.isEmpty {
            return issues.joined(separator: "; ") + "."
        }

        switch badge {
        case .online:
            return "Ready to print."
        case .offline:
            return "Printer is offline."
        case .disconnected:
            return "Printer is disconnected."
        case .coverOpen:
            return "Roll cover is open."
        case .paperOut:
            return "Paper roll is empty."
        case .paperNearEnd:
            return "Paper is running low."
        case .error:
            return "Printer error reported."
        }
    }
}
