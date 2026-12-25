import Foundation

/// Canonical localization keys shared across GlassPrint targets and pure-Foundation engines.
public enum L10nKey: String, CaseIterable, Sendable {
    // Common actions & chrome (21)
    case done
    case cancel
    case close
    case clear
    case delete
    case save
    case reset
    case skip
    case back
    case continueAction
    case print
    case printing
    case reprint
    case feedAndCut
    case settings
    case setupFlow
    case troubleshoot
    case allPrinters
    case history
    case macros
    case paste

    // Studio modes (5)
    case modeNote
    case modePhoto
    case modeQRLabel
    case modeTemplates
    case modeCreative

    // Creative tools (6)
    case toolDraw
    case toolBanner
    case toolPuzzles
    case toolCalendar
    case toolFiles
    case toolLabels

    // Language & onboarding (7)
    case languageTitle
    case languageSubtitle
    case chooseLanguage
    case startPrinting
    case alreadyConnectedTitle
    case chooseDifferentPrinter
    case continueWithConnected

    // Connection & real-time printer status (9)
    case notConnected
    case connecting
    case statusOnline
    case statusPaperNearEnd
    case statusPaperOut
    case statusCoverOpen
    case statusError
    case statusOffline
    case statusDisconnected

    // Extensions & handoff (2)
    case printImmediately
    case openInStudio

    // v2.2 Print Cart, Presets, Doc Scan & Shortcuts (6)
    case cart
    case addToCart
    case myPresets
    case savePreset
    case docScan
    case shortcuts
}

/// Pure-Foundation representation of a guided hardware troubleshooting step.
public struct LocalizedTroubleshootingStep: Identifiable, Sendable, Equatable {
    public let id: Int
    public let title: String
    public let detail: String
    public let icon: String

    public init(id: Int, title: String, detail: String, icon: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.icon = icon
    }
}

/// Zero-dependency runtime localization lookup for English, German, and Russian.
public enum L10n {
    public static func pick(en: String, de: String, ru: String, language: AppLanguage) -> String {
        switch language {
        case .english:
            en
        case .german:
            de
        case .russian:
            ru
        }
    }

    public static func t(_ key: L10nKey, _ language: AppLanguage) -> String {
        switch language {
        case .english:
            StringsEN.table[key] ?? key.rawValue
        case .german:
            StringsDE.table[key] ?? StringsEN.table[key] ?? key.rawValue
        case .russian:
            StringsRU.table[key] ?? StringsEN.table[key] ?? key.rawValue
        }
    }

    public static func tmm30SelfTestSteps(for language: AppLanguage) -> [LocalizedTroubleshootingStep] {
        switch language {
        case .english:
            StringsEN.selfTestSteps
        case .german:
            StringsDE.selfTestSteps
        case .russian:
            StringsRU.selfTestSteps
        }
    }

    public static func tmm30StatusSheetSteps(for language: AppLanguage) -> [LocalizedTroubleshootingStep] {
        switch language {
        case .english:
            StringsEN.statusSheetSteps
        case .german:
            StringsDE.statusSheetSteps
        case .russian:
            StringsRU.statusSheetSteps
        }
    }
}
