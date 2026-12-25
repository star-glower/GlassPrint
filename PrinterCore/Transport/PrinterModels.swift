import Foundation

public enum PrinterTransportType: String, Codable, CaseIterable, Sendable, Identifiable {
    case lanTCP
    case bluetoothMFi
    case simulatorMock

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch self {
        case .lanTCP:
            switch language {
            case .english: "LAN / Wi-Fi (TCP)"
            case .german: "LAN / WLAN (TCP)"
            case .russian: "LAN / Wi-Fi (TCP)"
            }
        case .bluetoothMFi:
            "Bluetooth (MFi)"
        case .simulatorMock:
            switch language {
            case .english: "Simulator"
            case .german: "Simulator"
            case .russian: "Симулятор"
            }
        }
    }

    public var systemImageName: String {
        switch self {
        case .lanTCP: "wifi"
        case .bluetoothMFi: "dot.radiowaves.left.and.right"
        case .simulatorMock: "printer.filled.and.paper"
        }
    }
}

public struct PrinterEndpoint: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let name: String
    public let transportType: PrinterTransportType
    public let host: String?
    public let port: UInt16?
    public let accessoryConnectionID: Int?
    public let serialNumber: String?
    public let modelName: String
    public let lastSeen: Date?

    public init(
        id: String,
        name: String,
        transportType: PrinterTransportType,
        host: String? = nil,
        port: UInt16? = nil,
        accessoryConnectionID: Int? = nil,
        serialNumber: String? = nil,
        modelName: String = "Epson TM-m30",
        lastSeen: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.transportType = transportType
        self.host = host
        self.port = port
        self.accessoryConnectionID = accessoryConnectionID
        self.serialNumber = serialNumber
        self.modelName = modelName
        self.lastSeen = lastSeen
    }

    public var endpointSummary: String {
        switch transportType {
        case .lanTCP:
            let resolvedHost = host ?? "unknown"
            let resolvedPort = port ?? 9100
            return "\(resolvedHost):\(resolvedPort)"
        case .bluetoothMFi:
            if let serialNumber, !serialNumber.isEmpty {
                return "Bluetooth MFi (\(serialNumber))"
            }
            if let accessoryConnectionID {
                return "Bluetooth MFi (#\(accessoryConnectionID))"
            }
            return "Bluetooth MFi"
        case .simulatorMock:
            return "In-App Simulator"
        }
    }

    public static func lan(
        name: String,
        host: String,
        port: UInt16 = 9100,
        modelName: String = "Epson TM-m30"
    ) -> PrinterEndpoint {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return PrinterEndpoint(
            id: "lan:\(trimmedHost.lowercased()):\(port)",
            name: name,
            transportType: .lanTCP,
            host: trimmedHost,
            port: port,
            accessoryConnectionID: nil,
            serialNumber: nil,
            modelName: modelName,
            lastSeen: Date()
        )
    }

    public static func bluetooth(
        name: String,
        connectionID: Int,
        serialNumber: String?,
        modelName: String = "Epson TM-m30"
    ) -> PrinterEndpoint {
        let cleanedSerial = serialNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedID: String
        if let cleanedSerial, !cleanedSerial.isEmpty {
            resolvedID = "bt:\(cleanedSerial)"
        } else {
            resolvedID = "bt:conn:\(connectionID)"
        }
        return PrinterEndpoint(
            id: resolvedID,
            name: name,
            transportType: .bluetoothMFi,
            host: nil,
            port: nil,
            accessoryConnectionID: connectionID,
            serialNumber: cleanedSerial,
            modelName: modelName,
            lastSeen: Date()
        )
    }

    public static let simulatorMock = PrinterEndpoint(
        id: "mock:tm-m30-simulator",
        name: "TM-m30 Simulator",
        transportType: .simulatorMock,
        host: "localhost",
        port: 9100,
        accessoryConnectionID: nil,
        serialNumber: "SIM-M335B-001",
        modelName: "Epson TM-m30 (Mock)",
        lastSeen: nil
    )
}

public enum PrinterConnectionState: Equatable, Sendable {
    case disconnected
    case connecting(PrinterEndpoint)
    case connected(PrinterEndpoint)
    case failed(String)
}

public struct PrintJobProgress: Sendable, Equatable {
    public let jobName: String
    public let bytesSent: Int
    public let totalBytes: Int

    public var fractionCompleted: Double {
        guard totalBytes > 0 else { return 0.0 }
        return min(1.0, max(0.0, Double(bytesSent) / Double(totalBytes)))
    }

    public init(jobName: String, bytesSent: Int, totalBytes: Int) {
        self.jobName = jobName
        self.bytesSent = bytesSent
        self.totalBytes = totalBytes
    }
}

public struct PrinterSettings: Codable, Equatable, Sendable {
    public var paperWidth: PaperWidth
    public var autoCut: Bool
    public var cutMode: CutMode
    public var extraFeedLinesBeforeCut: UInt8
    public var defaultDithering: DitheringAlgorithm
    public var cashDrawerEnabled: Bool
    public var cashDrawerPin: CashDrawerPin
    public var useSimulatorMock: Bool
    public var codePage: ESCPOSCodePage
    public var printDensityHint: Int
    public var printDarkness: PrintDarkness
    public var appLanguage: AppLanguage
    public var allowAutoPrintFromLinks: Bool

    private enum CodingKeys: String, CodingKey {
        case paperWidth
        case autoCut
        case cutMode
        case extraFeedLinesBeforeCut
        case defaultDithering
        case cashDrawerEnabled
        case cashDrawerPin
        case useSimulatorMock
        case codePage
        case printDensityHint
        case printDarkness
        case appLanguage
        case allowAutoPrintFromLinks
    }

    public init(
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial,
        extraFeedLinesBeforeCut: UInt8 = 4,
        defaultDithering: DitheringAlgorithm = .atkinson,
        cashDrawerEnabled: Bool = false,
        cashDrawerPin: CashDrawerPin = .pin2,
        useSimulatorMock: Bool = false,
        codePage: ESCPOSCodePage = .cp437,
        printDensityHint: Int = 100,
        printDarkness: PrintDarkness = .normal,
        appLanguage: AppLanguage = .english,
        allowAutoPrintFromLinks: Bool = false
    ) {
        self.paperWidth = paperWidth
        self.autoCut = autoCut
        self.cutMode = cutMode
        self.extraFeedLinesBeforeCut = extraFeedLinesBeforeCut
        self.defaultDithering = defaultDithering
        self.cashDrawerEnabled = cashDrawerEnabled
        self.cashDrawerPin = cashDrawerPin
        self.useSimulatorMock = useSimulatorMock
        self.codePage = codePage
        self.printDensityHint = printDensityHint
        self.printDarkness = printDarkness
        self.appLanguage = appLanguage
        self.allowAutoPrintFromLinks = allowAutoPrintFromLinks
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.paperWidth = try container.decode(PaperWidth.self, forKey: .paperWidth)
        self.autoCut = try container.decode(Bool.self, forKey: .autoCut)
        self.cutMode = try container.decode(CutMode.self, forKey: .cutMode)
        self.extraFeedLinesBeforeCut = try container.decode(UInt8.self, forKey: .extraFeedLinesBeforeCut)
        self.defaultDithering = try container.decode(DitheringAlgorithm.self, forKey: .defaultDithering)
        self.cashDrawerEnabled = try container.decode(Bool.self, forKey: .cashDrawerEnabled)
        self.cashDrawerPin = try container.decode(CashDrawerPin.self, forKey: .cashDrawerPin)
        self.useSimulatorMock = try container.decode(Bool.self, forKey: .useSimulatorMock)
        self.codePage = try container.decode(ESCPOSCodePage.self, forKey: .codePage)
        self.printDensityHint = try container.decode(Int.self, forKey: .printDensityHint)
        self.printDarkness = try container.decodeIfPresent(PrintDarkness.self, forKey: .printDarkness) ?? .normal
        self.appLanguage = try container.decodeIfPresent(AppLanguage.self, forKey: .appLanguage) ?? .english
        self.allowAutoPrintFromLinks = try container.decodeIfPresent(Bool.self, forKey: .allowAutoPrintFromLinks) ?? false
    }

    public static let `default` = PrinterSettings()
}

public enum DiagnosticsStatus: String, Codable, Sendable {
    case pass
    case warning
    case fail
    case pending
}

public struct DiagnosticsCheckResult: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let status: DiagnosticsStatus
    public let detail: String
    public let remediation: String?

    public init(
        id: String,
        title: String,
        status: DiagnosticsStatus,
        detail: String,
        remediation: String? = nil
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.detail = detail
        self.remediation = remediation
    }
}

public enum PrinterTransportError: Error, LocalizedError, Equatable, Sendable {
    case notConnected
    case connectionTimeout
    case connectionFailed(String)
    case invalidAddress(String)
    case writeFailed(String)
    case readFailed(String)
    case accessoryNotFound
    case accessorySessionFailed
    case permissionDenied(String)
    case printerError(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            "No printer is currently connected."
        case .connectionTimeout:
            "Connection to the printer timed out."
        case .connectionFailed(let detail):
            "Could not connect to the printer: \(detail)"
        case .invalidAddress(let address):
            "Invalid printer address: \(address)"
        case .writeFailed(let detail):
            "Failed to send data to the printer: \(detail)"
        case .readFailed(let detail):
            "Failed to read printer status: \(detail)"
        case .accessoryNotFound:
            "Bluetooth printer accessory was not found."
        case .accessorySessionFailed:
            "Could not open an External Accessory session with the printer."
        case .permissionDenied(let detail):
            "Permission denied: \(detail)"
        case .printerError(let detail):
            "Printer reported an error: \(detail)"
        case .cancelled:
            "The print operation was cancelled."
        }
    }
}
