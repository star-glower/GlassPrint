import Foundation

/// Shared App Group persistence used by both the GlassPrint app and Share Extension.
public enum SharedAppGroupStore {
    public static let appGroupID = "group.com.glassprint.shared"

    private static let pendingPayloadKey = "glassprint.pendingPrintPayload"
    private static let lastPrinterKey = "glassprint.lastPrinterEndpoint"
    private static let settingsKey = "glassprint.printerSettings"
    private static let setupCompletedKey = "glassprint.hasCompletedSetup"
    private static let favoritesStorageKey = "com.glassprint.favoritePrinters.v1"
    private static let pendingPayloadFileName = "pending_print_payload.json"

    /// Kind of content handed off from the Share Extension or deep link.
    public enum PayloadKind: String, Codable, Sendable {
        case text
        case url
        case imageData
        case pdfData
    }

    /// Serializable print payload exchanged between the Share Extension and host app.
    public struct SharedPrintPayload: Codable, Sendable, Equatable {
        public let id: UUID
        public let kind: PayloadKind
        public let title: String
        public let textContent: String?
        public let binaryData: Data?
        public let createdAt: Date

        public init(
            id: UUID = UUID(),
            kind: PayloadKind,
            title: String,
            textContent: String? = nil,
            binaryData: Data? = nil,
            createdAt: Date = Date()
        ) {
            self.id = id
            self.kind = kind
            self.title = title
            self.textContent = textContent
            self.binaryData = binaryData
            self.createdAt = createdAt
        }
    }

    /// Returns `true` when the App Group shared container is provisioned and accessible.
    public static var isAppGroupAvailable: Bool {
        #if canImport(Darwin)
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupID
        ) != nil
        #else
        false
        #endif
    }

    /// Suite name backed by the App Group when available, or `nil` to fall back to `UserDefaults.standard`.
    public static var activeUserDefaultsSuiteName: String? {
        isAppGroupAvailable ? appGroupID : nil
    }

    private static var defaults: UserDefaults {
        if let suiteName = activeUserDefaultsSuiteName,
           let suite = UserDefaults(suiteName: suiteName) {
            return suite
        }
        return .standard
    }

    private static var pendingPayloadFileURL: URL? {
        #if canImport(Darwin)
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupID
        ) else {
            return nil
        }
        return containerURL.appendingPathComponent(pendingPayloadFileName)
        #else
        return nil
        #endif
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Persists a pending share payload into the App Group container (or `UserDefaults` fallback).
    public static func savePendingPayload(_ payload: SharedPrintPayload) {
        guard let data = try? makeEncoder().encode(payload) else {
            return
        }

        if let fileURL = pendingPayloadFileURL {
            do {
                try data.write(to: fileURL, options: [.atomic])
                defaults.removeObject(forKey: pendingPayloadKey)
                return
            } catch {
                // Fall through to UserDefaults if container write fails.
            }
        }

        defaults.set(data, forKey: pendingPayloadKey)
    }

    /// Loads and removes the pending share payload so it is consumed exactly once.
    public static func consumePendingPayload() -> SharedPrintPayload? {
        let decoder = makeDecoder()

        if let fileURL = pendingPayloadFileURL,
           FileManager.default.fileExists(atPath: fileURL.path) {
            defer {
                try? FileManager.default.removeItem(at: fileURL)
            }
            if let data = try? Data(contentsOf: fileURL),
               let payload = try? decoder.decode(SharedPrintPayload.self, from: data) {
                defaults.removeObject(forKey: pendingPayloadKey)
                return payload
            }
        }

        guard let data = defaults.data(forKey: pendingPayloadKey) else {
            return nil
        }
        defaults.removeObject(forKey: pendingPayloadKey)
        return try? decoder.decode(SharedPrintPayload.self, from: data)
    }

    /// Saves the most recently connected printer endpoint for quick access and Share Extension reuse.
    public static func saveLastPrinter(_ endpoint: PrinterEndpoint) {
        guard let data = try? makeEncoder().encode(endpoint) else {
            return
        }
        defaults.set(data, forKey: lastPrinterKey)
    }

    /// Loads the most recently connected printer endpoint, if any.
    public static func loadLastPrinter() -> PrinterEndpoint? {
        guard let data = defaults.data(forKey: lastPrinterKey) else {
            return nil
        }
        return try? makeDecoder().decode(PrinterEndpoint.self, from: data)
    }

    /// Saves user printer preferences into the shared App Group store.
    public static func saveSettings(_ settings: PrinterSettings) {
        guard let data = try? makeEncoder().encode(settings) else {
            return
        }
        defaults.set(data, forKey: settingsKey)
    }

    /// Loads persisted printer preferences, falling back to `PrinterSettings.default`.
    public static func loadSettings() -> PrinterSettings {
        guard let data = defaults.data(forKey: settingsKey),
              let decoded = try? makeDecoder().decode(PrinterSettings.self, from: data) else {
            return .default
        }
        return decoded
    }

    /// Returns whether the user has completed or skipped the initial guided setup flow.
    public static func hasCompletedSetup() -> Bool {
        defaults.bool(forKey: setupCompletedKey)
    }

    /// Persists whether the user has completed or skipped the initial guided setup flow.
    public static func setHasCompletedSetup(_ completed: Bool) {
        defaults.set(completed, forKey: setupCompletedKey)
    }

    /// Loads saved favorite printers from the App Group defaults, matching
    /// `PrinterDiscoveryService`'s plain `JSONDecoder` format verbatim.
    public static func loadSavedFavorites() -> [PrinterEndpoint] {
        guard let data = defaults.data(forKey: favoritesStorageKey),
              let decoded = try? JSONDecoder().decode([PrinterEndpoint].self, from: data) else {
            return []
        }
        return decoded
    }
}
