import Foundation

/// Metadata record for a completed thermal print job stored in local history.
public struct PrintHistoryEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let modeLabel: String
    public let iconName: String
    public let timestamp: Date
    public let paperWidth: PaperWidth
    public let byteCount: Int
    public let previewSnippet: String
    public let payloadFileName: String

    public init(
        id: UUID = UUID(),
        title: String,
        modeLabel: String,
        iconName: String,
        timestamp: Date = Date(),
        paperWidth: PaperWidth,
        byteCount: Int,
        previewSnippet: String,
        payloadFileName: String
    ) {
        self.id = id
        self.title = title
        self.modeLabel = modeLabel
        self.iconName = iconName
        self.timestamp = timestamp
        self.paperWidth = paperWidth
        self.byteCount = byteCount
        self.previewSnippet = previewSnippet
        self.payloadFileName = payloadFileName
    }
}

/// Persistent local store for the most recent 25 ESC/POS print jobs and their raw `.bin` payloads.
/// Uses the app's Application Support directory (`GlassPrint/History/`) so it works without App Group entitlements.
@MainActor
public enum PrintHistoryStore {
    public static let maxEntries: Int = 25

    private static let indexFileName = "index.json"
    private static let relativeDirectoryComponents = ["GlassPrint", "History"]

    private static var historyDirectoryURL: URL? {
        guard let baseURL = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }

        return relativeDirectoryComponents.reduce(baseURL) { url, component in
            url.appendingPathComponent(component, isDirectory: true)
        }
    }

    private static func indexFileURL(in directoryURL: URL) -> URL {
        directoryURL.appendingPathComponent(indexFileName, isDirectory: false)
    }

    private static func safePayloadURL(for fileName: String, in directoryURL: URL) -> URL? {
        guard !fileName.isEmpty,
              fileName != ".",
              fileName != "..",
              !fileName.contains("/"),
              !fileName.contains("\\") else {
            return nil
        }
        return directoryURL.appendingPathComponent(fileName, isDirectory: false)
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

    private static func ensureDirectoryExists() -> URL? {
        guard let directoryURL = historyDirectoryURL else {
            return nil
        }
        do {
            try FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
            return directoryURL
        } catch {
            return nil
        }
    }

    /// Loads saved print history entries ordered from most recent to oldest.
    public static func loadEntries() -> [PrintHistoryEntry] {
        guard let directoryURL = historyDirectoryURL else {
            return []
        }
        let fileURL = indexFileURL(in: directoryURL)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? makeDecoder().decode([PrintHistoryEntry].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.timestamp > $1.timestamp }
    }

    /// Saves a job's metadata and raw ESC/POS payload, keeping only the most recent 25 jobs.
    @discardableResult
    public static func recordJob(
        title: String,
        modeLabel: String,
        iconName: String,
        paperWidth: PaperWidth,
        previewSnippet: String,
        data: Data
    ) -> PrintHistoryEntry {
        let id = UUID()
        let payloadFileName = "\(id.uuidString).bin"
        let entry = PrintHistoryEntry(
            id: id,
            title: title,
            modeLabel: modeLabel,
            iconName: iconName,
            timestamp: Date(),
            paperWidth: paperWidth,
            byteCount: data.count,
            previewSnippet: previewSnippet,
            payloadFileName: payloadFileName
        )

        guard let directoryURL = ensureDirectoryExists(),
              let payloadURL = safePayloadURL(for: payloadFileName, in: directoryURL) else {
            return entry
        }

        do {
            try data.write(to: payloadURL, options: [.atomic])
        } catch {
            return entry
        }

        var updatedEntries = loadEntries()
        updatedEntries.insert(entry, at: 0)
        updatedEntries.sort { $0.timestamp > $1.timestamp }

        let retainedEntries = Array(updatedEntries.prefix(maxEntries))
        let prunedEntries = updatedEntries.dropFirst(maxEntries)

        do {
            let encoded = try makeEncoder().encode(retainedEntries)
            try encoded.write(to: indexFileURL(in: directoryURL), options: [.atomic])
        } catch {
            try? FileManager.default.removeItem(at: payloadURL)
            return entry
        }

        for oldEntry in prunedEntries {
            if let oldPayloadURL = safePayloadURL(for: oldEntry.payloadFileName, in: directoryURL) {
                try? FileManager.default.removeItem(at: oldPayloadURL)
            }
        }

        return entry
    }

    /// Reads the stored raw ESC/POS payload bytes for a history entry.
    public static func loadPayloadData(for entry: PrintHistoryEntry) -> Data? {
        guard let directoryURL = historyDirectoryURL,
              let payloadURL = safePayloadURL(for: entry.payloadFileName, in: directoryURL),
              FileManager.default.fileExists(atPath: payloadURL.path) else {
            return nil
        }
        return try? Data(contentsOf: payloadURL)
    }

    /// Deletes a single print history entry and its stored `.bin` payload file.
    public static func delete(id: UUID) {
        guard let directoryURL = historyDirectoryURL else {
            return
        }

        let existing = loadEntries()
        let removed = existing.filter { $0.id == id }
        guard !removed.isEmpty else {
            return
        }

        let remaining = existing.filter { $0.id != id }
        do {
            let encoded = try makeEncoder().encode(remaining)
            try encoded.write(to: indexFileURL(in: directoryURL), options: [.atomic])
        } catch {
            return
        }

        for entry in removed {
            if let payloadURL = safePayloadURL(for: entry.payloadFileName, in: directoryURL) {
                try? FileManager.default.removeItem(at: payloadURL)
            }
        }
    }

    /// Removes all stored history metadata and raw `.bin` payload files.
    public static func clearAll() {
        guard let directoryURL = historyDirectoryURL,
              FileManager.default.fileExists(atPath: directoryURL.path) else {
            return
        }
        try? FileManager.default.removeItem(at: directoryURL)
    }
}
