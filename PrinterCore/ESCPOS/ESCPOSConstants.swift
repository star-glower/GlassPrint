import Foundation

/// Supported thermal receipt paper widths for Epson TM-m30 printers.
public enum PaperWidth: String, Codable, CaseIterable, Sendable, Identifiable {
    case mm80
    case mm58

    public var id: String { rawValue }

    /// Printable horizontal width in dots at 203 dpi.
    public var dotWidth: Int {
        switch self {
        case .mm80: return 576
        case .mm58: return 420
        }
    }

    /// Number of bytes per raster scanline (`ceil(dotWidth / 8)`).
    public var byteWidth: Int {
        switch self {
        case .mm80: return 72
        case .mm58: return 53
        }
    }

    /// Standard character columns per line using Font A (12x24 dots).
    public var charactersPerLineFontA: Int {
        switch self {
        case .mm80: return 48
        case .mm58: return 35
        }
    }

    /// Condensed character columns per line using Font B (9x17 dots).
    public var charactersPerLineFontB: Int {
        switch self {
        case .mm80: return 64
        case .mm58: return 46
        }
    }

    /// Nominal roll width in millimeters.
    public var millimeterWidth: Int {
        switch self {
        case .mm80: return 80
        case .mm58: return 58
        }
    }

    public var displayName: String {
        switch self {
        case .mm80: return "80mm (576 dots)"
        case .mm58: return "58mm (420 dots)"
        }
    }
}

/// Horizontal text justification (`ESC a n`).
public enum TextAlignment: UInt8, Codable, CaseIterable, Sendable {
    case left = 0
    case center = 1
    case right = 2
}

/// Resident bitmap font selection (`ESC M n`).
public enum TextFont: UInt8, Codable, CaseIterable, Sendable {
    case fontA = 0
    case fontB = 1
}

/// Underline thickness (`ESC - n`).
public enum UnderlineStyle: UInt8, Codable, CaseIterable, Sendable {
    case none = 0
    case single = 1
    case double = 2
}

/// Character magnification multiplier (`GS ! n`).
public enum TextSizeScale: UInt8, Codable, CaseIterable, Sendable {
    case x1 = 0
    case x2 = 1
    case x3 = 2
    case x4 = 3
}

/// Character code page selection (`ESC t n`, or `FS ( C` for UTF-8).
public enum ESCPOSCodePage: UInt8, Codable, CaseIterable, Sendable, Identifiable {
    case cp437 = 0
    case wpc1252 = 16
    case cp858 = 19
    case utf8 = 255

    public var id: UInt8 { rawValue }

    public var displayName: String {
        switch self {
        case .cp437: return "PC437 (USA, Standard Europe)"
        case .wpc1252: return "WPC1252 (Windows Latin-1)"
        case .cp858: return "PC858 (Euro)"
        case .utf8: return "UTF-8 (Unicode)"
        }
    }
}

/// Paper cutter operation mode (`GS V m n`).
public enum CutMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case partial
    case full

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .partial: return "Partial Cut"
        case .full: return "Full Cut"
        }
    }
}

/// Cash drawer kick-out connector pin (`ESC p m t1 t2`).
public enum CashDrawerPin: UInt8, Codable, CaseIterable, Sendable, Identifiable {
    case pin2 = 0
    case pin5 = 1

    public var id: UInt8 { rawValue }

    public var displayName: String {
        switch self {
        case .pin2: return "Pin 2 (Drawer 1)"
        case .pin5: return "Pin 5 (Drawer 2)"
        }
    }
}

/// Monochrome dithering method for thermal raster output.
public enum DitheringAlgorithm: String, Codable, CaseIterable, Sendable, Identifiable {
    case atkinson
    case floydSteinberg
    case bayer4x4
    case sierraLite
    case threshold

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .atkinson: return "Atkinson"
        case .floydSteinberg: return "Floyd-Steinberg"
        case .bayer4x4: return "Bayer 4×4"
        case .sierraLite: return "Sierra Lite"
        case .threshold: return "Threshold"
        }
    }
}

/// Gamma-based darkness preset for thermal raster output.
public enum PrintDarkness: String, Codable, CaseIterable, Sendable, Identifiable {
    case light
    case normal
    case dark
    case extraCrisp

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .light: return "Light"
        case .normal: return "Normal"
        case .dark: return "Dark"
        case .extraCrisp: return "Extra Crisp"
        }
    }

    public var gammaValue: Double {
        switch self {
        case .light: return 0.80
        case .normal: return 1.0
        case .dark: return 1.25
        case .extraCrisp: return 1.55
        }
    }
}

/// Common ESC/POS protocol control bytes.
public enum ESCPOSControlByte {
    public static let esc: UInt8 = 0x1B
    public static let gs: UInt8 = 0x1D
    public static let fs: UInt8 = 0x1C
    public static let dle: UInt8 = 0x10
    public static let eot: UInt8 = 0x04
    public static let lf: UInt8 = 0x0A
}
