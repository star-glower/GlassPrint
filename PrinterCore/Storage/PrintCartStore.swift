import Foundation

/// Cutting behavior used when draining queued jobs from ``PrintCartStore``.
public enum PrintCartCutMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case cutAfterEach
    case continuousRoll

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch self {
        case .cutAfterEach:
            L10n.pick(
                en: "Cut After Each",
                de: "Nach jedem schneiden",
                ru: "Отрезать каждый",
                language: language
            )
        case .continuousRoll:
            L10n.pick(
                en: "Continuous Roll",
                de: "Endlosrolle",
                ru: "Сплошная лента",
                language: language
            )
        }
    }
}

/// Persistent queue item representing a print job staged in the print cart.
public struct PrintCartItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var modeLabel: String
    public var iconName: String
    public var previewSnippet: String
    public var paperWidth: PaperWidth
    public var copies: Int
    public var payloadFileName: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        modeLabel: String,
        iconName: String,
        previewSnippet: String,
        paperWidth: PaperWidth,
        copies: Int = 1,
        payloadFileName: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.modeLabel = modeLabel
        self.iconName = iconName
        self.previewSnippet = previewSnippet
        self.paperWidth = paperWidth
        self.copies = min(max(copies, 1), 10)
        self.payloadFileName = payloadFileName
        self.createdAt = createdAt
    }
}

/// Pure-Foundation persistent store for staged ESC/POS batch print items and raw payload files.
/// Defaults to Application Support (`GlassPrint/Cart/`), and accepts an injectable directory for tests.
public enum PrintCartStore {
    public static let minCopies: Int = 1
    public static let maxCopies: Int = 10

    private static let indexFileName = "index.json"
    private static let relativeDirectoryComponents = ["GlassPrint", "Cart"]

    private static func resolvedDirectoryURL(baseDirectoryURL: URL?) -> URL? {
        if let baseDirectoryURL {
            return baseDirectoryURL
        }
        guard let appSupportURL = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }
        return relativeDirectoryComponents.reduce(appSupportURL) { url, component in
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

    private static func ensureDirectoryExists(baseDirectoryURL: URL?) -> URL? {
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL) else {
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

    private static func clampedCopies(_ copies: Int) -> Int {
        min(max(copies, minCopies), maxCopies)
    }

    private static func writeIndex(_ items: [PrintCartItem], to directoryURL: URL) -> Bool {
        do {
            let encoded = try makeEncoder().encode(items)
            try encoded.write(to: indexFileURL(in: directoryURL), options: [.atomic])
            return true
        } catch {
            return false
        }
    }

    /// Loads staged print cart items in queue order.
    public static func load(from baseDirectoryURL: URL? = nil) -> [PrintCartItem] {
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL) else {
            return []
        }
        let fileURL = indexFileURL(in: directoryURL)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? makeDecoder().decode([PrintCartItem].self, from: data) else {
            return []
        }
        return decoded
    }

    /// Writes `payload` and appends (or replaces by `id`) `item` in the cart queue.
    @discardableResult
    public static func enqueue(
        item: PrintCartItem,
        payload: Data,
        in baseDirectoryURL: URL? = nil
    ) -> [PrintCartItem] {
        let existing = load(from: baseDirectoryURL)
        guard let directoryURL = ensureDirectoryExists(baseDirectoryURL: baseDirectoryURL),
              let payloadURL = safePayloadURL(for: item.payloadFileName, in: directoryURL) else {
            return existing
        }

        let payloadExistedBefore = FileManager.default.fileExists(atPath: payloadURL.path)
        let previousPayloadData = payloadExistedBefore ? (try? Data(contentsOf: payloadURL)) : nil

        do {
            try payload.write(to: payloadURL, options: [.atomic])
        } catch {
            return existing
        }

        var normalizedItem = item
        normalizedItem.copies = clampedCopies(item.copies)

        var updated = existing
        var removedOldPayloadName: String?
        if let existingIndex = updated.firstIndex(where: { $0.id == normalizedItem.id }) {
            let previousFileName = updated[existingIndex].payloadFileName
            if previousFileName != normalizedItem.payloadFileName {
                removedOldPayloadName = previousFileName
            }
            updated[existingIndex] = normalizedItem
        } else {
            updated.append(normalizedItem)
        }

        guard writeIndex(updated, to: directoryURL) else {
            if let previousPayloadData {
                try? previousPayloadData.write(to: payloadURL, options: [.atomic])
            } else if !payloadExistedBefore {
                try? FileManager.default.removeItem(at: payloadURL)
            }
            return existing
        }

        if let removedOldPayloadName,
           !updated.contains(where: { $0.payloadFileName == removedOldPayloadName }),
           let oldURL = safePayloadURL(for: removedOldPayloadName, in: directoryURL) {
            try? FileManager.default.removeItem(at: oldURL)
        }

        return updated
    }

    /// Updates copy count for the matching item, clamped to `1...10`.
    @discardableResult
    public static func updateCopies(
        id: UUID,
        copies: Int,
        in baseDirectoryURL: URL? = nil
    ) -> [PrintCartItem] {
        let existing = load(from: baseDirectoryURL)
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL),
              let index = existing.firstIndex(where: { $0.id == id }) else {
            return existing
        }

        var updated = existing
        updated[index].copies = clampedCopies(copies)
        guard writeIndex(updated, to: directoryURL) else {
            return existing
        }
        return updated
    }

    /// Reorders queue items using SwiftUI-compatible `IndexSet` + destination offset semantics.
    @discardableResult
    public static func move(
        fromOffsets source: IndexSet,
        toOffset destination: Int,
        in baseDirectoryURL: URL? = nil
    ) -> [PrintCartItem] {
        let existing = load(from: baseDirectoryURL)
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL),
              !source.isEmpty else {
            return existing
        }

        let validSource = source.filter { $0 >= 0 && $0 < existing.count }.sorted()
        guard !validSource.isEmpty else {
            return existing
        }

        let clampedDestination = min(max(0, destination), existing.count)
        let moving = validSource.map { existing[$0] }
        let sourceSet = Set(validSource)

        var updated: [PrintCartItem] = []
        updated.reserveCapacity(existing.count)
        for index in existing.indices where !sourceSet.contains(index) {
            updated.append(existing[index])
        }

        let offsetAdjustment = validSource.filter { $0 < clampedDestination }.count
        let insertIndex = min(max(0, clampedDestination - offsetAdjustment), updated.count)
        updated.insert(contentsOf: moving, at: insertIndex)

        guard updated != existing, writeIndex(updated, to: directoryURL) else {
            return updated == existing ? updated : existing
        }
        return updated
    }

    /// Removes the item matching `id` and deletes its payload file if unreferenced by remaining items.
    @discardableResult
    public static func remove(
        id: UUID,
        in baseDirectoryURL: URL? = nil
    ) -> [PrintCartItem] {
        let existing = load(from: baseDirectoryURL)
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL) else {
            return existing
        }

        let removed = existing.filter { $0.id == id }
        guard !removed.isEmpty else {
            return existing
        }

        let remaining = existing.filter { $0.id != id }
        guard writeIndex(remaining, to: directoryURL) else {
            return existing
        }

        let retainedFileNames = Set(remaining.map(\.payloadFileName))
        for entry in removed where !retainedFileNames.contains(entry.payloadFileName) {
            if let payloadURL = safePayloadURL(for: entry.payloadFileName, in: directoryURL) {
                try? FileManager.default.removeItem(at: payloadURL)
            }
        }
        return remaining
    }

    /// Removes all queued items and payload files.
    public static func clear(in baseDirectoryURL: URL? = nil) {
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL),
              FileManager.default.fileExists(atPath: directoryURL.path) else {
            return
        }
        try? FileManager.default.removeItem(at: directoryURL)
    }

    /// Reads the stored raw ESC/POS payload bytes for a cart item.
    public static func loadPayload(
        for item: PrintCartItem,
        in baseDirectoryURL: URL? = nil
    ) -> Data? {
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL),
              let payloadURL = safePayloadURL(for: item.payloadFileName, in: directoryURL),
              FileManager.default.fileExists(atPath: payloadURL.path) else {
            return nil
        }
        return try? Data(contentsOf: payloadURL)
    }

    /// Builds a compact dotted roll separator followed by 2 line feeds for continuous-roll batch jobs.
    public static func buildContinuousSeparatorESCPOS(paperWidth: PaperWidth) -> Data {
        ESCPOSBuilder.build(paperWidth: paperWidth) { builder in
            builder.alignment(.left)
            builder.font(.fontA)
            builder.textSize(width: .x1, height: .x1)
            builder.bold(false)
            builder.inverse(false)
            builder.underline(.none)
            builder.defaultLineSpacing()
            builder.horizontalRule(character: ".")
            builder.feed(lines: 2)
        }
    }
}
