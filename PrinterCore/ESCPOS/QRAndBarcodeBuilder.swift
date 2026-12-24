import Foundation

/// QR Code Reed-Solomon error correction level (`GS ( k` fn 169).
public enum QRErrorCorrection: UInt8, Codable, CaseIterable, Sendable, Identifiable {
    case low = 48
    case medium = 49
    case quartile = 50
    case high = 51

    public var id: UInt8 { rawValue }

    public var displayName: String {
        switch self {
        case .low: return "L (7%)"
        case .medium: return "M (15%)"
        case .quartile: return "Q (25%)"
        case .high: return "H (30%)"
        }
    }
}

/// QR Code symbol model (`GS ( k` fn 165).
public enum QRModel: UInt8, Sendable {
    case model1 = 49
    case model2 = 50
    case micro = 51
}

/// Wi-Fi authentication type for `WIFI:` QR payloads.
public enum WiFiSecurityType: String, Codable, CaseIterable, Sendable, Identifiable {
    case wpa = "WPA"
    case wep = "WEP"
    case none = "nopass"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wpa: return "WPA/WPA2/WPA3"
        case .wep: return "WEP"
        case .none: return "Open (No Password)"
        }
    }
}

/// 1D linear barcode symbologies supported by Epson TM-m30 printers.
public enum BarcodeSymbology: String, Codable, CaseIterable, Sendable, Identifiable {
    case code128
    case ean13
    case upca
    case code39

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .code128: return "Code 128"
        case .ean13: return "EAN-13"
        case .upca: return "UPC-A"
        case .code39: return "Code 39"
        }
    }
}

/// Human-readable interpretation (HRI) text position (`GS H n`).
public enum BarcodeHRIPosition: UInt8, Codable, CaseIterable, Sendable {
    case none = 0
    case above = 1
    case below = 2
    case both = 3
}

/// Validation failures thrown when building 1D barcode commands.
public enum BarcodeValidationError: Error, LocalizedError, Equatable, Sendable {
    case emptyContent
    case invalidEAN13Length(Int)
    case invalidEAN13Digits
    case invalidUPCALength(Int)
    case invalidCode39Characters
    case unsupportedASCII

    public var errorDescription: String? {
        switch self {
        case .emptyContent:
            return "Barcode content cannot be empty."
        case .invalidEAN13Length(let count):
            return "EAN-13 requires 12 or 13 digits (got \(count))."
        case .invalidEAN13Digits:
            return "EAN-13 content must contain ASCII digits (0-9) only."
        case .invalidUPCALength(let count):
            return "UPC-A requires 11 or 12 digits (got \(count))."
        case .invalidCode39Characters:
            return "Code 39 supports only A-Z, 0-9, space, and - . $ / + %."
        case .unsupportedASCII:
            return "Barcode content contains unsupported characters for this symbology."
        }
    }
}

/// Builders for ESC/POS 2D QR Code (`GS ( k`) and 1D barcode (`GS k`) command sequences.
public enum QRAndBarcodeBuilder {
    /// Generates a ZXing / iOS Camera compatible `WIFI:` QR code payload string.
    /// Escapes `\`, `;`, `,`, `"`, and `:`.
    public static func wifiPayload(
        ssid: String,
        password: String,
        security: WiFiSecurityType,
        isHidden: Bool = false
    ) -> String {
        let escapedSSID = escapeWiFiField(ssid)
        let escapedPassword = escapeWiFiField(password)

        var payload = "WIFI:T:\(security.rawValue);S:\(escapedSSID);"
        if security != .none || !password.isEmpty {
            payload += "P:\(escapedPassword);"
        }
        if isHidden {
            payload += "H:true;"
        }
        payload += ";"
        return payload
    }

    /// Generates a vCard 3.0 QR code payload string with escaped `\`, `;`, `,`, and newlines.
    public static func vCardPayload(
        fullName: String,
        organization: String = "",
        phone: String = "",
        email: String = "",
        website: String = ""
    ) -> String {
        var lines: [String] = [
            "BEGIN:VCARD",
            "VERSION:3.0"
        ]

        let trimmedName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            let parts = trimmedName.split(whereSeparator: { $0.isWhitespace })
            if parts.count >= 2, let last = parts.last {
                let first = parts.dropLast().joined(separator: " ")
                lines.append("N:\(escapeVCardValue(String(last)));\(escapeVCardValue(first));;;")
            } else {
                lines.append("N:\(escapeVCardValue(trimmedName));;;;")
            }
            lines.append("FN:\(escapeVCardValue(trimmedName))")
        }

        let trimmedOrg = organization.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedOrg.isEmpty {
            lines.append("ORG:\(escapeVCardValue(trimmedOrg))")
        }

        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPhone.isEmpty {
            lines.append("TEL:\(escapeVCardValue(trimmedPhone))")
        }

        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedEmail.isEmpty {
            lines.append("EMAIL:\(escapeVCardValue(trimmedEmail))")
        }

        let trimmedWebsite = website.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedWebsite.isEmpty {
            lines.append("URL:\(escapeVCardValue(trimmedWebsite))")
        }

        lines.append("END:VCARD")
        return lines.joined(separator: "\n")
    }

    /// Encodes a complete ESC/POS QR code print sequence using `GS ( k` functions
    /// 165 (model), 167 (module size), 169 (error correction), 180 (store data), and 181 (print).
    public static func qrCodeCommands(
        content: String,
        moduleSize: UInt8 = 6,
        errorCorrection: QRErrorCorrection = .medium,
        model: QRModel = .model2
    ) -> Data {
        let payload = Array(content.utf8)
        guard !payload.isEmpty else { return Data() }

        let storeLength = payload.count + 3
        guard storeLength <= 7092 else { return Data() }

        let clampedSize = min(max(moduleSize, 1), 16)
        let pL = UInt8(storeLength & 0xFF)
        let pH = UInt8((storeLength >> 8) & 0xFF)

        var bytes: [UInt8] = []
        bytes.reserveCapacity(36 + payload.count)

        // Function 165: Select model [1D 28 6B 04 00 31 41 model 00]
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, model.rawValue, 0x00])
        // Function 167: Set module size [1D 28 6B 03 00 31 43 size]
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, clampedSize])
        // Function 169: Set error correction level [1D 28 6B 03 00 31 45 ec]
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, errorCorrection.rawValue])
        // Function 180: Store data in symbol storage area [1D 28 6B pL pH 31 50 30 d1..dk]
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30])
        bytes.append(contentsOf: payload)
        // Function 181: Print symbol data [1D 28 6B 03 00 31 51 30]
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30])

        return Data(bytes)
    }

    /// Validates `content` and encodes ESC/POS `GS h`, `GS w`, `GS H`, and `GS k m n d1..dn` commands.
    public static func barcodeCommands(
        content: String,
        symbology: BarcodeSymbology,
        height: UInt8 = 80,
        moduleWidth: UInt8 = 2,
        hriPosition: BarcodeHRIPosition = .below
    ) throws -> Data {
        guard !content.isEmpty else {
            throw BarcodeValidationError.emptyContent
        }

        let symbologyCode: UInt8
        let encodedPayload: [UInt8]

        switch symbology {
        case .code128:
            let rawBytes = Array(content.utf8)
            guard rawBytes.allSatisfy({ $0 >= 0x20 && $0 <= 0x7E }) else {
                throw BarcodeValidationError.unsupportedASCII
            }
            // Prepend Code Set B selector ("{B") required by Epson TM-m30, and escape literal '{'.
            var code128Bytes: [UInt8] = [0x7B, 0x42]
            code128Bytes.reserveCapacity(2 + rawBytes.count)
            for byte in rawBytes {
                if byte == 0x7B {
                    code128Bytes.append(0x7B)
                }
                code128Bytes.append(byte)
            }
            guard code128Bytes.count <= 255 else {
                throw BarcodeValidationError.unsupportedASCII
            }
            symbologyCode = 73
            encodedPayload = code128Bytes

        case .ean13:
            let rawBytes = Array(content.utf8)
            guard rawBytes.count == 12 || rawBytes.count == 13 else {
                throw BarcodeValidationError.invalidEAN13Length(content.count)
            }
            guard rawBytes.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else {
                throw BarcodeValidationError.invalidEAN13Digits
            }
            symbologyCode = 67
            encodedPayload = rawBytes

        case .upca:
            let rawBytes = Array(content.utf8)
            guard rawBytes.count == 11 || rawBytes.count == 12 else {
                throw BarcodeValidationError.invalidUPCALength(content.count)
            }
            guard rawBytes.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else {
                throw BarcodeValidationError.unsupportedASCII
            }
            symbologyCode = 65
            encodedPayload = rawBytes

        case .code39:
            let rawBytes = Array(content.utf8)
            guard rawBytes.count <= 255 else {
                throw BarcodeValidationError.invalidCode39Characters
            }
            guard rawBytes.allSatisfy(isValidCode39Byte) else {
                throw BarcodeValidationError.invalidCode39Characters
            }
            symbologyCode = 69
            encodedPayload = rawBytes
        }

        let clampedHeight = max(height, 1)
        let clampedWidth = min(max(moduleWidth, 2), 6)

        var bytes: [UInt8] = []
        bytes.reserveCapacity(13 + encodedPayload.count)

        // GS h n: Barcode height in dots
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x68, clampedHeight])
        // GS w n: Barcode module width (2...6)
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x77, clampedWidth])
        // GS H n: HRI character print position
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x48, hriPosition.rawValue])
        // GS k m n d1..dn: Print barcode (format B)
        bytes.append(contentsOf: [ESCPOSControlByte.gs, 0x6B, symbologyCode, UInt8(encodedPayload.count)])
        bytes.append(contentsOf: encodedPayload)

        return Data(bytes)
    }

    // MARK: - Helpers

    private static func escapeWiFiField(_ value: String) -> String {
        var escaped = ""
        escaped.reserveCapacity(value.count)
        for char in value {
            switch char {
            case "\\", ";", ",", "\"", ":":
                escaped.append("\\")
                escaped.append(char)
            default:
                escaped.append(char)
            }
        }
        return escaped
    }

    private static func escapeVCardValue(_ value: String) -> String {
        let normalized = value
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var escaped = ""
        escaped.reserveCapacity(normalized.count)
        for char in normalized {
            switch char {
            case "\\":
                escaped.append("\\\\")
            case ";":
                escaped.append("\\;")
            case ",":
                escaped.append("\\,")
            case "\n":
                escaped.append("\\n")
            default:
                escaped.append(char)
            }
        }
        return escaped
    }

    private static func isValidCode39Byte(_ byte: UInt8) -> Bool {
        if (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x5A) {
            return true
        }
        switch byte {
        case 0x20, 0x2D, 0x2E, 0x24, 0x2F, 0x2B, 0x25: // ' ', '-', '.', '$', '/', '+', '%'
            return true
        default:
            return false
        }
    }
}
