import Foundation

/// Supported UI and receipt localization languages.
public enum AppLanguage: String, Codable, CaseIterable, Sendable, Identifiable {
    case english = "en"
    case german = "de"
    case russian = "ru"

    public var id: String { rawValue }

    public var nativeDisplayName: String {
        switch self {
        case .english: return "English"
        case .german: return "Deutsch"
        case .russian: return "Русский"
        }
    }

    public var shortCode: String {
        switch self {
        case .english: return "EN"
        case .german: return "DE"
        case .russian: return "RU"
        }
    }

    public var flag: String {
        switch self {
        case .english: return "🇺🇸"
        case .german: return "🇩🇪"
        case .russian: return "🇷🇺"
        }
    }

    public var localeIdentifier: String {
        switch self {
        case .english: return "en"
        case .german: return "de"
        case .russian: return "ru"
        }
    }

    /// Recommended printer character code page for this language.
    public var recommendedCodePage: ESCPOSCodePage {
        switch self {
        case .english, .german: return .wpc1252
        case .russian: return .cp866
        }
    }
}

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
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.mm80, .english): return "80mm (576 dots)"
        case (.mm80, .german): return "80 mm (576 Punkte)"
        case (.mm80, .russian): return "80 мм (576 точек)"
        case (.mm58, .english): return "58mm (420 dots)"
        case (.mm58, .german): return "58 mm (420 Punkte)"
        case (.mm58, .russian): return "58 мм (420 точек)"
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
    case cp866 = 17
    case cp858 = 19
    case utf8 = 255

    public var id: UInt8 { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.cp437, .english): return "PC437 (USA, Standard Europe)"
        case (.cp437, .german): return "PC437 (USA, Standard Europa)"
        case (.cp437, .russian): return "PC437 (США, Стандарт Европа)"
        case (.wpc1252, .english): return "WPC1252 (Windows Latin-1)"
        case (.wpc1252, .german): return "WPC1252 (Windows Lateinisch-1)"
        case (.wpc1252, .russian): return "WPC1252 (Windows Латиница-1)"
        case (.cp866, .english): return "PC866 (Cyrillic / Русский)"
        case (.cp866, .german): return "PC866 (Kyrillisch / Русский)"
        case (.cp866, .russian): return "PC866 (Кириллица / Русский)"
        case (.cp858, .english): return "PC858 (Euro)"
        case (.cp858, .german): return "PC858 (Euro)"
        case (.cp858, .russian): return "PC858 (Евро)"
        case (.utf8, .english): return "UTF-8 (Unicode)"
        case (.utf8, .german): return "UTF-8 (Unicode)"
        case (.utf8, .russian): return "UTF-8 (Юникод)"
        }
    }
}

/// Paper cutter operation mode (`GS V m n`).
public enum CutMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case partial
    case full

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.partial, .english): return "Partial Cut"
        case (.partial, .german): return "Teilschnitt"
        case (.partial, .russian): return "Частичный отрез"
        case (.full, .english): return "Full Cut"
        case (.full, .german): return "Vollschnitt"
        case (.full, .russian): return "Полный отрез"
        }
    }
}

/// Cash drawer kick-out connector pin (`ESC p m t1 t2`).
public enum CashDrawerPin: UInt8, Codable, CaseIterable, Sendable, Identifiable {
    case pin2 = 0
    case pin5 = 1

    public var id: UInt8 { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.pin2, .english): return "Pin 2 (Drawer 1)"
        case (.pin2, .german): return "Pin 2 (Kassenschublade 1)"
        case (.pin2, .russian): return "Контакт 2 (Ящик 1)"
        case (.pin5, .english): return "Pin 5 (Drawer 2)"
        case (.pin5, .german): return "Pin 5 (Kassenschublade 2)"
        case (.pin5, .russian): return "Контакт 5 (Ящик 2)"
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
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.atkinson, .russian): return "Аткинсон"
        case (.atkinson, _): return "Atkinson"
        case (.floydSteinberg, .russian): return "Флойд–Стейнберг"
        case (.floydSteinberg, _): return "Floyd-Steinberg"
        case (.bayer4x4, .russian): return "Байер 4×4"
        case (.bayer4x4, _): return "Bayer 4×4"
        case (.sierraLite, .russian): return "Сьерра Лайт"
        case (.sierraLite, _): return "Sierra Lite"
        case (.threshold, .english): return "Threshold"
        case (.threshold, .german): return "Schwellenwert"
        case (.threshold, .russian): return "Порог"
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
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.light, .english): return "Light"
        case (.light, .german): return "Hell"
        case (.light, .russian): return "Светлый"
        case (.normal, .english): return "Normal"
        case (.normal, .german): return "Normal"
        case (.normal, .russian): return "Обычный"
        case (.dark, .english): return "Dark"
        case (.dark, .german): return "Dunkel"
        case (.dark, .russian): return "Тёмный"
        case (.extraCrisp, .english): return "Extra Crisp"
        case (.extraCrisp, .german): return "Extra scharf"
        case (.extraCrisp, .russian): return "Ультрачёткий"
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
