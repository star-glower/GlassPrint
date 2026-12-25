import Foundation

/// Serializable quick-note payload stored inside a ``SavedPrintPreset``.
public struct QuickNotePresetData: Codable, Equatable, Sendable {
    public var title: String
    public var body: String
    public var includeTimestamp: Bool

    public init(
        title: String = "",
        body: String = "",
        includeTimestamp: Bool = true
    ) {
        self.title = title
        self.body = body
        self.includeTimestamp = includeTimestamp
    }
}

/// Serializable QR/Wi-Fi/vCard/barcode label payload stored inside a ``SavedPrintPreset``.
public struct QRLabelPresetData: Codable, Equatable, Sendable {
    public var headline: String
    public var subtitle: String
    public var kindRawValue: String
    public var wifiSSID: String
    public var wifiPassword: String
    public var wifiSecurity: WiFiSecurityType
    public var wifiHidden: Bool
    public var textOrURL: String
    public var vcardName: String
    public var vcardOrg: String
    public var vcardPhone: String
    public var vcardEmail: String
    public var vcardWebsite: String
    public var barcodePayload: String
    public var barcodeSymbology: BarcodeSymbology
    public var footer: String

    public init(
        headline: String = "",
        subtitle: String = "",
        kindRawValue: String = "wifi",
        wifiSSID: String = "",
        wifiPassword: String = "",
        wifiSecurity: WiFiSecurityType = .wpa,
        wifiHidden: Bool = false,
        textOrURL: String = "",
        vcardName: String = "",
        vcardOrg: String = "",
        vcardPhone: String = "",
        vcardEmail: String = "",
        vcardWebsite: String = "",
        barcodePayload: String = "",
        barcodeSymbology: BarcodeSymbology = .code128,
        footer: String = ""
    ) {
        self.headline = headline
        self.subtitle = subtitle
        self.kindRawValue = kindRawValue
        self.wifiSSID = wifiSSID
        self.wifiPassword = wifiPassword
        self.wifiSecurity = wifiSecurity
        self.wifiHidden = wifiHidden
        self.textOrURL = textOrURL
        self.vcardName = vcardName
        self.vcardOrg = vcardOrg
        self.vcardPhone = vcardPhone
        self.vcardEmail = vcardEmail
        self.vcardWebsite = vcardWebsite
        self.barcodePayload = barcodePayload
        self.barcodeSymbology = barcodeSymbology
        self.footer = footer
    }
}

/// Typed printable document payload carried by a user-saved preset.
public enum SavedPresetPayload: Codable, Equatable, Sendable {
    case quickNote(QuickNotePresetData)
    case qrLabel(QRLabelPresetData)
    case template(ReceiptTemplateDocument)
    case banner(BannerDocument)
    case label(ThermalLabelDocument)

    public var kindDisplayName: String {
        kindDisplayName(for: .english)
    }

    public func kindDisplayName(for language: AppLanguage) -> String {
        switch self {
        case .quickNote:
            L10n.t(.modeNote, language)
        case .qrLabel:
            L10n.t(.modeQRLabel, language)
        case .template:
            L10n.t(.modeTemplates, language)
        case .banner:
            L10n.t(.toolBanner, language)
        case .label:
            L10n.t(.toolLabels, language)
        }
    }

    public var systemImage: String {
        switch self {
        case .quickNote:
            "note.text"
        case .qrLabel:
            "qrcode"
        case .template:
            "doc.plaintext"
        case .banner:
            "textformat.size.larger"
        case .label:
            "tag"
        }
    }
}

/// Persistent user-authored print preset reusable across GlassPrint editors.
public struct SavedPrintPreset: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var isPinned: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var payload: SavedPresetPayload

    public init(
        id: UUID = UUID(),
        name: String,
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        payload: SavedPresetPayload
    ) {
        self.id = id
        self.name = name
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.payload = payload
    }

    public var kindDisplayName: String {
        payload.kindDisplayName
    }

    public func kindDisplayName(for language: AppLanguage) -> String {
        payload.kindDisplayName(for: language)
    }

    public var systemImage: String {
        payload.systemImage
    }
}

/// Pure-Foundation JSON store for user-saved print presets.
/// Defaults to Application Support (`GlassPrint/Presets/`), and accepts an injectable directory for tests.
public enum CustomPresetStore {
    private static let presetsFileName = "presets.json"
    private static let relativeDirectoryComponents = ["GlassPrint", "Presets"]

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

    private static func presetsFileURL(in directoryURL: URL) -> URL {
        directoryURL.appendingPathComponent(presetsFileName, isDirectory: false)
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

    private static func makeEncoder(prettyPrinted: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        }
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func sorted(_ presets: [SavedPrintPreset]) -> [SavedPrintPreset] {
        presets.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// Loads saved presets ordered with pinned items first, then newest `updatedAt`.
    public static func load(from baseDirectoryURL: URL? = nil) -> [SavedPrintPreset] {
        guard let directoryURL = resolvedDirectoryURL(baseDirectoryURL: baseDirectoryURL) else {
            return []
        }
        let fileURL = presetsFileURL(in: directoryURL)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? makeDecoder().decode([SavedPrintPreset].self, from: data) else {
            return []
        }
        return sorted(decoded)
    }

    /// Persists the full preset collection atomically, sorted with pinned items first and newest `updatedAt`.
    @discardableResult
    public static func save(
        _ presets: [SavedPrintPreset],
        to baseDirectoryURL: URL? = nil
    ) -> [SavedPrintPreset] {
        let ordered = sorted(presets)
        guard let directoryURL = ensureDirectoryExists(baseDirectoryURL: baseDirectoryURL) else {
            return ordered
        }
        do {
            let data = try makeEncoder().encode(ordered)
            try data.write(to: presetsFileURL(in: directoryURL), options: [.atomic])
        } catch {
            return load(from: baseDirectoryURL)
        }
        return ordered
    }

    /// Inserts a new preset or replaces an existing preset with the same `id`.
    @discardableResult
    public static func upsert(
        _ preset: SavedPrintPreset,
        in baseDirectoryURL: URL? = nil
    ) -> [SavedPrintPreset] {
        var presets = load(from: baseDirectoryURL)
        if let existingIndex = presets.firstIndex(where: { $0.id == preset.id }) {
            presets[existingIndex] = preset
        } else {
            presets.append(preset)
        }
        return save(presets, to: baseDirectoryURL)
    }

    /// Renames the preset matching `id` if the trimmed name is non-empty.
    @discardableResult
    public static func rename(
        id: UUID,
        to newName: String,
        in baseDirectoryURL: URL? = nil
    ) -> [SavedPrintPreset] {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        var presets = load(from: baseDirectoryURL)
        guard !trimmedName.isEmpty,
              let index = presets.firstIndex(where: { $0.id == id }) else {
            return presets
        }
        presets[index].name = trimmedName
        presets[index].updatedAt = Date()
        return save(presets, to: baseDirectoryURL)
    }

    /// Duplicates the preset matching `id` with a fresh `UUID`, unpinned state, and current timestamps.
    @discardableResult
    public static func duplicate(
        id: UUID,
        in baseDirectoryURL: URL? = nil
    ) -> [SavedPrintPreset] {
        var presets = load(from: baseDirectoryURL)
        guard let original = presets.first(where: { $0.id == id }) else {
            return presets
        }
        let now = Date()
        let copy = SavedPrintPreset(
            id: UUID(),
            name: "\(original.name) Copy",
            isPinned: false,
            createdAt: now,
            updatedAt: now,
            payload: original.payload
        )
        presets.append(copy)
        return save(presets, to: baseDirectoryURL)
    }

    /// Toggles `isPinned` for the preset matching `id` and refreshes its `updatedAt` timestamp.
    @discardableResult
    public static func togglePinned(
        id: UUID,
        in baseDirectoryURL: URL? = nil
    ) -> [SavedPrintPreset] {
        var presets = load(from: baseDirectoryURL)
        guard let index = presets.firstIndex(where: { $0.id == id }) else {
            return presets
        }
        presets[index].isPinned.toggle()
        presets[index].updatedAt = Date()
        return save(presets, to: baseDirectoryURL)
    }

    /// Removes the preset matching `id`.
    @discardableResult
    public static func delete(
        id: UUID,
        in baseDirectoryURL: URL? = nil
    ) -> [SavedPrintPreset] {
        let presets = load(from: baseDirectoryURL)
        let filtered = presets.filter { $0.id != id }
        guard filtered.count != presets.count else {
            return presets
        }
        return save(filtered, to: baseDirectoryURL)
    }

    /// Encodes `presets` into deterministic, pretty-printed ISO8601 JSON data for export/sharing.
    public static func exportJSONData(_ presets: [SavedPrintPreset]) throws -> Data {
        try makeEncoder(prettyPrinted: true).encode(sorted(presets))
    }

    /// Decodes ISO8601 JSON presets and merges them into storage, reassigning colliding UUIDs cleanly.
    @discardableResult
    public static func importJSONData(
        _ data: Data,
        mergingInto baseDirectoryURL: URL? = nil
    ) throws -> [SavedPrintPreset] {
        let incoming = try makeDecoder().decode([SavedPrintPreset].self, from: data)
        var merged = load(from: baseDirectoryURL)
        var usedIDs = Set(merged.map(\.id))

        for var preset in incoming {
            if usedIDs.contains(preset.id) {
                var freshID = UUID()
                while usedIDs.contains(freshID) {
                    freshID = UUID()
                }
                preset.id = freshID
            }
            usedIDs.insert(preset.id)
            merged.append(preset)
        }

        return save(merged, to: baseDirectoryURL)
    }
}
