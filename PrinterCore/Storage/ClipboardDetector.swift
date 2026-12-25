import Foundation

/// Classified printable text payload detected from the clipboard.
public enum ClipboardPayloadKind: Equatable, Sendable {
    case url(String)
    case wifi(ssid: String, password: String, security: String, hidden: Bool)
    case multilineNote(String)
    case shortText(String)
}

/// Pure-Foundation classifier for raw clipboard strings including `WIFI:` QR payloads and URLs.
public enum ClipboardDetector {
    /// Classifies raw clipboard text into a Wi-Fi config, HTTP/HTTPS URL, multiline note, or short text.
    public static func classify(_ rawText: String?) -> ClipboardPayloadKind? {
        guard let rawText else { return nil }
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let wifi = parseWiFiPayload(trimmed) {
            return wifi
        }

        if isHTTPURL(trimmed) {
            return .url(trimmed)
        }

        let normalized = trimmed
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        if normalized.contains(where: \.isNewline) {
            return .multilineNote(normalized)
        }

        return .shortText(normalized)
    }

    // MARK: - Wi-Fi Payload Parser (`WIFI:T:...;S:...;P:...;H:...;;`)

    private static func parseWiFiPayload(_ text: String) -> ClipboardPayloadKind? {
        let prefix = text.prefix(5)
        guard prefix.count == 5, prefix.uppercased() == "WIFI:" else {
            return nil
        }

        let body = text.dropFirst(5)
        guard body.contains(";") else {
            return nil
        }

        let segments = splitUnescaped(body, separator: ";")
        var securityValue: String?
        var ssidValue: String?
        var passwordValue: String = ""
        var hiddenValue: Bool = false

        for segment in segments {
            guard !segment.isEmpty,
                  let colonIndex = firstUnescapedIndex(of: ":", in: segment) else {
                continue
            }

            let rawKey = String(segment[..<colonIndex]).trimmingCharacters(in: .whitespaces).uppercased()
            let rawValue = String(segment[segment.index(after: colonIndex)...])
            let value = unescapeWiFiField(rawValue)

            switch rawKey {
            case "T":
                securityValue = value.trimmingCharacters(in: .whitespaces)
            case "S":
                ssidValue = value
            case "P":
                passwordValue = value
            case "H":
                let normalizedHidden = value.trimmingCharacters(in: .whitespaces).lowercased()
                hiddenValue = (normalizedHidden == "true" || normalizedHidden == "1")
            default:
                continue
            }
        }

        guard let ssid = ssidValue, !ssid.isEmpty else {
            return nil
        }

        let normalizedSecurity: String
        if let rawSecurity = securityValue, !rawSecurity.isEmpty {
            switch rawSecurity.uppercased() {
            case "WPA", "WPA2", "WPA3":
                normalizedSecurity = rawSecurity.uppercased()
            case "WEP":
                normalizedSecurity = "WEP"
            case "NOPASS":
                normalizedSecurity = "nopass"
            default:
                normalizedSecurity = rawSecurity
            }
        } else {
            normalizedSecurity = passwordValue.isEmpty ? "nopass" : "WPA"
        }

        return .wifi(
            ssid: ssid,
            password: passwordValue,
            security: normalizedSecurity,
            hidden: hiddenValue
        )
    }

    private static func splitUnescaped(_ input: Substring, separator: Character) -> [Substring] {
        var parts: [Substring] = []
        var segmentStart = input.startIndex
        var index = input.startIndex
        var isEscaped = false

        while index < input.endIndex {
            let char = input[index]
            if isEscaped {
                isEscaped = false
            } else if char == "\\" {
                isEscaped = true
            } else if char == separator {
                parts.append(input[segmentStart..<index])
                segmentStart = input.index(after: index)
            }
            index = input.index(after: index)
        }

        if segmentStart < input.endIndex {
            parts.append(input[segmentStart..<input.endIndex])
        }
        return parts
    }

    private static func firstUnescapedIndex(of target: Character, in input: Substring) -> Substring.Index? {
        var index = input.startIndex
        var isEscaped = false

        while index < input.endIndex {
            let char = input[index]
            if isEscaped {
                isEscaped = false
            } else if char == "\\" {
                isEscaped = true
            } else if char == target {
                return index
            }
            index = input.index(after: index)
        }
        return nil
    }

    private static func unescapeWiFiField(_ value: String) -> String {
        var result = ""
        result.reserveCapacity(value.count)
        var isEscaped = false

        for char in value {
            if isEscaped {
                result.append(char)
                isEscaped = false
            } else if char == "\\" {
                isEscaped = true
            } else {
                result.append(char)
            }
        }

        if isEscaped {
            result.append("\\")
        }
        return result
    }

    // MARK: - URL Detection

    private static func isHTTPURL(_ text: String) -> Bool {
        guard !text.contains(where: { $0.isWhitespace || $0.isNewline }),
              let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return false
        }
        return true
    }
}
