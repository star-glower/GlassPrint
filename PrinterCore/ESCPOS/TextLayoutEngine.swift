import Foundation

/// Parsed block produced by ``TextLayoutEngine/parseMarkdownLite(_:)``.
public enum MarkdownBlock: Sendable, Equatable {
    case heading(String)
    case paragraph(String)
    case boldLine(String)
    case checklistItem(text: String, isChecked: Bool)
    case bulletItem(String)
    case keyValue(left: String, right: String)
    case divider
    case blankLine
}

/// Pure Foundation text wrapping, column formatting, lightweight markdown parsing,
/// and deterministic single-byte / UTF-8 encoding for ESC/POS printers.
public enum TextLayoutEngine {
    /// Word-wraps `text` to at most `maxColumns` characters per line.
    /// Explicit line breaks (`\r\n`, `\r`, `\n`) are preserved.
    /// Words longer than `maxColumns` are hard-wrapped on character boundaries.
    public static func wrap(_ text: String, maxColumns: Int) -> [String] {
        let limit = max(1, maxColumns)
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let rawLines = normalized.components(separatedBy: "\n")
        var result: [String] = []
        result.reserveCapacity(rawLines.count)

        for rawLine in rawLines {
            if rawLine.isEmpty {
                result.append("")
                continue
            }

            if rawLine.count <= limit {
                result.append(rawLine)
                continue
            }

            var currentLine = ""
            var currentCount = 0
            let tokens = tokenizePreservingWords(rawLine)

            for token in tokens {
                if token.isWhitespace {
                    if currentCount == 0 {
                        continue
                    }
                    if currentCount + token.text.count <= limit {
                        currentLine.append(token.text)
                        currentCount += token.text.count
                    } else {
                        result.append(trimTrailingWhitespace(currentLine))
                        currentLine = ""
                        currentCount = 0
                    }
                } else {
                    let word = token.text
                    let wordCount = word.count

                    if currentCount == 0 {
                        if wordCount <= limit {
                            currentLine = word
                            currentCount = wordCount
                        } else {
                            let chunks = chunkString(word, size: limit)
                            for index in 0..<(chunks.count - 1) {
                                result.append(chunks[index])
                            }
                            if let last = chunks.last {
                                currentLine = last
                                currentCount = last.count
                            }
                        }
                    } else if currentCount + wordCount <= limit {
                        currentLine.append(word)
                        currentCount += wordCount
                    } else {
                        result.append(trimTrailingWhitespace(currentLine))
                        currentLine = ""
                        currentCount = 0

                        if wordCount <= limit {
                            currentLine = word
                            currentCount = wordCount
                        } else {
                            let chunks = chunkString(word, size: limit)
                            for index in 0..<(chunks.count - 1) {
                                result.append(chunks[index])
                            }
                            if let last = chunks.last {
                                currentLine = last
                                currentCount = last.count
                            }
                        }
                    }
                }
            }

            let finalLine = trimTrailingWhitespace(currentLine)
            if !finalLine.isEmpty || result.isEmpty {
                result.append(finalLine)
            }
        }

        return result
    }

    /// Formats a left-aligned label and right-aligned value into a single line of width `totalColumns`.
    public static func formatColumns(
        left: String,
        right: String,
        totalColumns: Int,
        fillChar: Character = " "
    ) -> String {
        guard totalColumns > 0 else { return "" }

        let leftCount = left.count
        let rightCount = right.count

        if leftCount + rightCount < totalColumns {
            let padding = String(repeating: fillChar, count: totalColumns - leftCount - rightCount)
            return left + padding + right
        }

        if leftCount + rightCount == totalColumns {
            return left + right
        }

        if rightCount >= totalColumns {
            return String(right.prefix(totalColumns))
        }

        if rightCount == totalColumns - 1 {
            return String(fillChar) + right
        }

        let maxLeft = totalColumns - rightCount - 1
        return String(left.prefix(maxLeft)) + String(fillChar) + right
    }

    /// Generates a horizontal rule repeated to `columns` characters.
    public static func horizontalRule(columns: Int, character: Character = "-") -> String {
        guard columns > 0 else { return "" }
        return String(repeating: character, count: columns)
    }

    /// Parses lightweight receipt markdown into structured blocks.
    public static func parseMarkdownLite(_ source: String) -> [MarkdownBlock] {
        let normalized = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        if normalized.isEmpty {
            return []
        }

        let lines = normalized.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        blocks.reserveCapacity(lines.count)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                blocks.append(.blankLine)
                continue
            }

            if isDividerLine(trimmed) {
                blocks.append(.divider)
                continue
            }

            if let heading = parseHeading(trimmed) {
                blocks.append(.heading(heading))
                continue
            }

            if let checklist = parseChecklist(trimmed) {
                blocks.append(.checklistItem(text: checklist.text, isChecked: checklist.isChecked))
                continue
            }

            if let bullet = parseBullet(trimmed) {
                blocks.append(.bulletItem(bullet))
                continue
            }

            if let bold = parseBoldLine(trimmed) {
                blocks.append(.boldLine(bold))
                continue
            }

            if let pair = parseKeyValue(trimmed) {
                blocks.append(.keyValue(left: pair.left, right: pair.right))
                continue
            }

            blocks.append(.paragraph(trimmed))
        }

        return blocks
    }

    /// Encodes `text` for the specified ESC/POS code page without relying on CoreFoundation
    /// encoding constants unavailable on Linux Swift.
    public static func encodeText(_ text: String, codePage: ESCPOSCodePage) -> Data {
        if codePage == .utf8 {
            return Data(text.utf8)
        }

        var bytes = [UInt8]()
        bytes.reserveCapacity(text.utf8.count)

        let table: [UInt32: UInt8]
        switch codePage {
        case .cp437:
            table = cp437Map
        case .wpc1252:
            table = wpc1252Map
        case .cp858:
            table = cp858Map
        case .utf8:
            return Data(text.utf8)
        }

        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value <= 0x7F {
                bytes.append(UInt8(value))
            } else if let mapped = table[value] {
                bytes.append(mapped)
            } else if let fallback = asciiFallback(for: value) {
                bytes.append(contentsOf: fallback)
            } else {
                bytes.append(0x3F) // '?'
            }
        }

        return Data(bytes)
    }

    // MARK: - Wrapping Helpers

    private struct Token {
        let text: String
        let isWhitespace: Bool
    }

    private static func tokenizePreservingWords(_ line: String) -> [Token] {
        var tokens: [Token] = []
        var buffer = ""
        var currentIsWhitespace: Bool?

        for char in line {
            let isSpace = char.isWhitespace
            if let existing = currentIsWhitespace, existing != isSpace {
                tokens.append(Token(text: buffer, isWhitespace: existing))
                buffer = ""
            }
            currentIsWhitespace = isSpace
            buffer.append(char)
        }

        if let existing = currentIsWhitespace, !buffer.isEmpty {
            tokens.append(Token(text: buffer, isWhitespace: existing))
        }

        return tokens
    }

    private static func chunkString(_ string: String, size: Int) -> [String] {
        var chunks: [String] = []
        var start = string.startIndex
        while start < string.endIndex {
            let end = string.index(start, offsetBy: size, limitedBy: string.endIndex) ?? string.endIndex
            chunks.append(String(string[start..<end]))
            start = end
        }
        return chunks
    }

    private static func trimTrailingWhitespace(_ string: String) -> String {
        var end = string.endIndex
        while end > string.startIndex {
            let prev = string.index(before: end)
            if string[prev].isWhitespace {
                end = prev
            } else {
                break
            }
        }
        return String(string[..<end])
    }

    // MARK: - Markdown Helpers

    private static func isDividerLine(_ trimmed: String) -> Bool {
        guard trimmed.count >= 3, let first = trimmed.first else { return false }
        guard first == "-" || first == "*" || first == "=" || first == "_" else { return false }
        return trimmed.allSatisfy { $0 == first }
    }

    private static func parseHeading(_ trimmed: String) -> String? {
        var hashCount = 0
        var index = trimmed.startIndex
        while index < trimmed.endIndex && trimmed[index] == "#" {
            hashCount += 1
            index = trimmed.index(after: index)
        }
        guard (1...6).contains(hashCount), index < trimmed.endIndex, trimmed[index].isWhitespace else {
            return nil
        }
        let content = trimmed[index...].trimmingCharacters(in: .whitespaces)
        return content.isEmpty ? nil : content
    }

    private static func parseChecklist(_ trimmed: String) -> (text: String, isChecked: Bool)? {
        let prefixes: [(String, Bool)] = [
            ("- [x] ", true),
            ("- [X] ", true),
            ("- [ ] ", false),
            ("* [x] ", true),
            ("* [X] ", true),
            ("* [ ] ", false)
        ]

        for (prefix, checked) in prefixes where trimmed.hasPrefix(prefix) {
            let text = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            return (text: text, isChecked: checked)
        }

        let exactItems: [(String, Bool)] = [
            ("- [x]", true),
            ("- [X]", true),
            ("- [ ]", false),
            ("* [x]", true),
            ("* [X]", true),
            ("* [ ]", false)
        ]

        for (exact, checked) in exactItems where trimmed == exact {
            return (text: "", isChecked: checked)
        }

        return nil
    }

    private static func parseBullet(_ trimmed: String) -> String? {
        let prefixes = ["- ", "* ", "\u{2022} ", "-\t", "*\t"]
        for prefix in prefixes where trimmed.hasPrefix(prefix) {
            let text = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : text
        }
        return nil
    }

    private static func parseBoldLine(_ trimmed: String) -> String? {
        guard trimmed.count >= 4, trimmed.hasPrefix("**"), trimmed.hasSuffix("**") else {
            return nil
        }
        let inner = String(trimmed.dropFirst(2).dropLast(2))
        guard !inner.isEmpty, !inner.contains("**") else {
            return nil
        }
        return inner
    }

    private static func parseKeyValue(_ trimmed: String) -> (left: String, right: String)? {
        if let range = trimmed.range(of: "::") {
            let left = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !left.isEmpty && !right.isEmpty && !right.contains("::") {
                return (left: left, right: right)
            }
        }

        let pipeParts = trimmed.components(separatedBy: "|")
        if pipeParts.count == 2 {
            let left = pipeParts[0].trimmingCharacters(in: .whitespaces)
            let right = pipeParts[1].trimmingCharacters(in: .whitespaces)
            if !left.isEmpty && !right.isEmpty {
                return (left: left, right: right)
            }
        }

        return nil
    }

    // MARK: - Code Page Tables

    private static func asciiFallback(for scalarValue: UInt32) -> [UInt8]? {
        switch scalarValue {
        case 0x00A0: return [0x20]             // NBSP -> space
        case 0x2010, 0x2011, 0x2012, 0x2013, 0x2014, 0x2015, 0x2212:
            return [0x2D]                      // '-'
        case 0x2018, 0x2019, 0x201A, 0x201B:
            return [0x27]                      // '\''
        case 0x201C, 0x201D, 0x201E, 0x201F:
            return [0x22]                      // '"'
        case 0x2022:
            return [0x2A]                      // bullet -> '*'
        case 0x2026:
            return [0x2E, 0x2E, 0x2E]          // '...'
        case 0x20AC:
            return Array("EUR".utf8)           // Euro fallback (CP437)
        case 0x2122:
            return Array("TM".utf8)
        default:
            return nil
        }
    }

    private static let wpc1252Map: [UInt32: UInt8] = {
        var map: [UInt32: UInt8] = [:]
        for value in UInt32(0xA0)...UInt32(0xFF) {
            map[value] = UInt8(value)
        }
        let overrides: [(UInt32, UInt8)] = [
            (0x20AC, 0x80), (0x201A, 0x82), (0x0192, 0x83), (0x201E, 0x84),
            (0x2026, 0x85), (0x2020, 0x86), (0x2021, 0x87), (0x02C6, 0x88),
            (0x2030, 0x89), (0x0160, 0x8A), (0x2039, 0x8B), (0x0152, 0x8C),
            (0x017D, 0x8E), (0x2018, 0x91), (0x2019, 0x92), (0x201C, 0x93),
            (0x201D, 0x94), (0x2022, 0x95), (0x2013, 0x96), (0x2014, 0x97),
            (0x02DC, 0x98), (0x2122, 0x99), (0x0161, 0x9A), (0x203A, 0x9B),
            (0x0153, 0x9C), (0x017E, 0x9E), (0x0178, 0x9F)
        ]
        for (scalar, byte) in overrides {
            map[scalar] = byte
        }
        return map
    }()

    private static let cp437Map: [UInt32: UInt8] = {
        let highScalars: [UInt32] = [
            // 0x80 - 0x8F
            0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7,
            0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5,
            // 0x90 - 0x9F
            0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9,
            0x00FF, 0x00D6, 0x00DC, 0x00A2, 0x00A3, 0x00A5, 0x20A7, 0x0192,
            // 0xA0 - 0xAF
            0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA,
            0x00BF, 0x2310, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB,
            // 0xB0 - 0xBF
            0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x2561, 0x2562, 0x2556,
            0x2555, 0x2563, 0x2551, 0x2557, 0x255D, 0x255C, 0x255B, 0x2510,
            // 0xC0 - 0xCF
            0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x255E, 0x255F,
            0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x2567,
            // 0xD0 - 0xDF
            0x2568, 0x2564, 0x2565, 0x2559, 0x2558, 0x2552, 0x2553, 0x256B,
            0x256A, 0x2518, 0x250C, 0x2588, 0x2584, 0x258C, 0x2590, 0x2580,
            // 0xE0 - 0xEF
            0x03B1, 0x00DF, 0x0393, 0x03C0, 0x03A3, 0x03C3, 0x00B5, 0x03C4,
            0x03A6, 0x0398, 0x03A9, 0x03B4, 0x221E, 0x03C6, 0x03B5, 0x2229,
            // 0xF0 - 0xFF
            0x2261, 0x00B1, 0x2265, 0x2264, 0x2320, 0x2321, 0x00F7, 0x2248,
            0x00B0, 0x2219, 0x00B7, 0x221A, 0x207F, 0x00B2, 0x25A0, 0x00A0
        ]
        var map: [UInt32: UInt8] = [:]
        map.reserveCapacity(highScalars.count)
        for (offset, scalar) in highScalars.enumerated() {
            map[scalar] = UInt8(0x80 + offset)
        }
        return map
    }()

    private static let cp858Map: [UInt32: UInt8] = {
        let highScalars: [UInt32] = [
            // 0x80 - 0x8F
            0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7,
            0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5,
            // 0x90 - 0x9F
            0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9,
            0x00FF, 0x00D6, 0x00DC, 0x00F8, 0x00A3, 0x00D8, 0x00D7, 0x0192,
            // 0xA0 - 0xAF
            0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA,
            0x00BF, 0x00AE, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB,
            // 0xB0 - 0xBF
            0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x00C1, 0x00C2, 0x00C0,
            0x00A9, 0x2563, 0x2551, 0x2557, 0x255D, 0x00A2, 0x00A5, 0x2510,
            // 0xC0 - 0xCF
            0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x00E3, 0x00C3,
            0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x00A4,
            // 0xD0 - 0xDF (0xD5 is Euro sign U+20AC in CP858)
            0x00F0, 0x00D0, 0x00CA, 0x00CB, 0x00C8, 0x20AC, 0x00CD, 0x00CE,
            0x00CF, 0x2518, 0x250C, 0x2588, 0x2584, 0x00A6, 0x00CC, 0x2580,
            // 0xE0 - 0xEF
            0x00D3, 0x00DF, 0x00D4, 0x00D2, 0x00F5, 0x00D5, 0x00B5, 0x00FE,
            0x00DE, 0x00DA, 0x00DB, 0x00D9, 0x00FD, 0x00DD, 0x00AF, 0x00B4,
            // 0xF0 - 0xFF
            0x00AD, 0x00B1, 0x2017, 0x00BE, 0x00B6, 0x00A7, 0x00F7, 0x00B8,
            0x00B0, 0x00A8, 0x00B7, 0x00B9, 0x00B3, 0x00B2, 0x25A0, 0x00A0
        ]
        var map: [UInt32: UInt8] = [:]
        map.reserveCapacity(highScalars.count)
        for (offset, scalar) in highScalars.enumerated() {
            map[scalar] = UInt8(0x80 + offset)
        }
        return map
    }()
}
