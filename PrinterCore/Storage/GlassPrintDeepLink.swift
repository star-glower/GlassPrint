import Foundation

/// Parsed action produced from a `glassprint://` deep link URL.
public enum GlassPrintDeepLinkAction: Equatable, Sendable {
    case share
    case setup
    case feed(cutMode: CutMode?)
    case note(title: String?, text: String, includeTimestamp: Bool?, autoPrint: Bool, enqueue: Bool)
    case qr(headline: String?, data: String, footer: String?, autoPrint: Bool, enqueue: Bool)
    case banner(text: String, subtitle: String?, autoPrint: Bool, enqueue: Bool)
    case fortune(autoPrint: Bool, enqueue: Bool)
    case puzzle(kindRawValue: String?, autoPrint: Bool, enqueue: Bool)
}

/// Pure-Foundation parser for `glassprint://` URL schemes and Shortcuts actions.
public enum GlassPrintDeepLink {
    public static let scheme = "glassprint"

    /// Parses a `glassprint://` URL into a typed action, returning `nil` for unsupported or incomplete links.
    public static func parse(_ url: URL) -> GlassPrintDeepLinkAction? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == scheme else {
            return nil
        }

        let hostAction = components.host?.lowercased()
        let pathAction = components.path
            .split(separator: "/")
            .first
            .map { String($0).lowercased() }

        guard let action = (hostAction?.isEmpty == false ? hostAction : pathAction) else {
            return nil
        }

        let queryMap = makeQueryDictionary(from: components.queryItems)
        let autoPrint = parseTruthyFlag(queryMap["autoprint"])
        let enqueue = parseTruthyFlag(queryMap["queue"])

        switch action {
        case "share":
            return .share

        case "setup":
            return .setup

        case "feed":
            let rawCutMode = nonEmptyTrimmed(queryMap["cutmode"] ?? queryMap["cut"])?.lowercased()
            let cutMode: CutMode?
            switch rawCutMode {
            case "partial":
                cutMode = .partial
            case "full":
                cutMode = .full
            default:
                cutMode = nil
            }
            return .feed(cutMode: cutMode)

        case "note":
            guard let text = nonEmptyTrimmed(queryMap["text"]) else {
                return nil
            }
            let title = nonEmptyTrimmed(queryMap["title"])
            let includeTimestamp = parseOptionalBool(queryMap["timestamp"])
            return .note(
                title: title,
                text: text,
                includeTimestamp: includeTimestamp,
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        case "qr":
            guard let data = nonEmptyTrimmed(queryMap["data"]) else {
                return nil
            }
            let headline = nonEmptyTrimmed(queryMap["headline"])
            let footer = nonEmptyTrimmed(queryMap["footer"])
            return .qr(
                headline: headline,
                data: data,
                footer: footer,
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        case "banner":
            guard let text = nonEmptyTrimmed(queryMap["text"]) else {
                return nil
            }
            let subtitle = nonEmptyTrimmed(queryMap["subtitle"])
            return .banner(
                text: text,
                subtitle: subtitle,
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        case "fortune":
            return .fortune(autoPrint: autoPrint, enqueue: enqueue)

        case "puzzle":
            let kindRawValue = nonEmptyTrimmed(queryMap["kind"])
            return .puzzle(
                kindRawValue: kindRawValue,
                autoPrint: autoPrint,
                enqueue: enqueue
            )

        default:
            return nil
        }
    }

    // MARK: - Helpers

    private static func makeQueryDictionary(from items: [URLQueryItem]?) -> [String: String] {
        guard let items else { return [:] }
        var map: [String: String] = [:]
        map.reserveCapacity(items.count)
        for item in items {
            let key = item.name.lowercased()
            if map[key] == nil, let value = item.value {
                map[key] = value
            }
        }
        return map
    }

    private static func nonEmptyTrimmed(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func parseTruthyFlag(_ value: String?) -> Bool {
        parseOptionalBool(value) ?? false
    }

    private static func parseOptionalBool(_ value: String?) -> Bool? {
        guard let normalized = nonEmptyTrimmed(value)?.lowercased() else {
            return nil
        }
        switch normalized {
        case "1", "true", "yes":
            return true
        case "0", "false", "no":
            return false
        default:
            return nil
        }
    }
}
