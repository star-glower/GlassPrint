import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public enum StudioMode: String, CaseIterable, Identifiable, Sendable {
    case note
    case photo
    case qrLabel
    case templates
    case creative

    public var id: String { rawValue }

    public var title: String {
        title(for: .english)
    }

    public func title(for language: AppLanguage) -> String {
        switch self {
        case .note:
            return L10n.t(.modeNote, language)
        case .photo:
            return L10n.t(.modePhoto, language)
        case .qrLabel:
            return L10n.t(.modeQRLabel, language)
        case .templates:
            return L10n.t(.modeTemplates, language)
        case .creative:
            return L10n.t(.modeCreative, language)
        }
    }

    public var systemImage: String {
        switch self {
        case .note:
            return "note.text"
        case .photo:
            return "photo"
        case .qrLabel:
            return "qrcode"
        case .templates:
            return "list.bullet.rectangle"
        case .creative:
            return "sparkles"
        }
    }
}

public enum CreativeTool: String, CaseIterable, Identifiable, Sendable {
    case draw
    case banner
    case puzzle
    case calendarFun
    case labels
    case fileImport

    public var id: String { rawValue }

    public var title: String {
        title(for: .english)
    }

    public func title(for language: AppLanguage) -> String {
        switch self {
        case .draw:
            return L10n.t(.toolDraw, language)
        case .banner:
            return L10n.t(.toolBanner, language)
        case .puzzle:
            return L10n.t(.toolPuzzles, language)
        case .calendarFun:
            return L10n.t(.toolCalendar, language)
        case .labels:
            return L10n.t(.toolLabels, language)
        case .fileImport:
            return L10n.t(.toolFiles, language)
        }
    }

    public var systemImage: String {
        switch self {
        case .draw:
            return "pencil.tip.crop.circle"
        case .banner:
            return "textformat.size"
        case .puzzle:
            return "puzzlepiece.extension"
        case .calendarFun:
            return "calendar"
        case .labels:
            return "tag.fill"
        case .fileImport:
            return "doc.text"
        }
    }
}

public struct QuickNoteModel: Equatable, Sendable {
    public var title: String
    public var body: String
    public var includeTimestamp: Bool

    public init(
        title: String = "Studio Checklist",
        body: String = QuickNoteModel.defaultBody,
        includeTimestamp: Bool = true
    ) {
        self.title = title
        self.body = body
        self.includeTimestamp = includeTimestamp
    }

    public static let defaultBody: String = """
    # Morning Check
    - [x] Verify TM-m30 paper roll
    - [ ] Draft receipt layout ideas
    - [ ] Test Atkinson photo dithering
    ---
    - Native ESC/POS thermal output
    - Zero proprietary SDKs
    ---
    Subtotal: $18.00
    Tax: $1.44
    Total: $19.44
    """

    public static func defaultNote(for language: AppLanguage) -> QuickNoteModel {
        switch language {
        case .english:
            return QuickNoteModel(
                title: "Studio Checklist",
                body: defaultBody,
                includeTimestamp: true
            )
        case .german:
            return QuickNoteModel(
                title: "Studio-Checkliste",
                body: """
                # Morgen-Check
                - [x] TM-m30 Papierrolle prüfen
                - [ ] Bon-Layout entwerfen
                - [ ] Atkinson-Rasterung testen
                ---
                - Natives ESC/POS-Drucken
                - Keine proprietären SDKs
                ---
                Zwischensumme: 18,00 €
                MwSt.: 1,44 €
                Gesamt: 19,44 €
                """,
                includeTimestamp: true
            )
        case .russian:
            return QuickNoteModel(
                title: "Чек-лист студии",
                body: """
                # Утренняя проверка
                - [x] Проверить рулон TM-m30
                - [ ] Набросать макет чека
                - [ ] Проверить дизеринг Аткинсона
                ---
                - Прямая печать ESC/POS
                - Без проприетарных SDK
                ---
                Подытог: 1800 ₽
                Скидка: 150 ₽
                Итого: 1650 ₽
                """,
                includeTimestamp: true
            )
        }
    }
}

public enum PhotoCaptureMode: String, CaseIterable, Identifiable, Sendable {
    case single
    case photobooth
    case docScan

    public var id: String { rawValue }

    public var displayName: String {
        displayName(for: .english)
    }

    public func displayName(for language: AppLanguage) -> String {
        switch self {
        case .single:
            return L10n.pick(en: "Single", de: "Einzelbild", ru: "Фото", language: language)
        case .photobooth:
            return L10n.pick(en: "Photobooth", de: "Fotostreifen", ru: "Фотобудка", language: language)
        case .docScan:
            return L10n.t(.docScan, language)
        }
    }
}

public struct PhotoPrintModel: Equatable, Sendable {
    public var sourceImage: UIImage?
    public var ditheringAlgorithm: DitheringAlgorithm
    public var adjustments: ImageAdjustmentOptions
    public var caption: String
    public var showBorderFrame: Bool
    public var previewImage: UIImage?
    public var photoboothImages: [UIImage]
    public var captureMode: PhotoCaptureMode
    public var showSprockets: Bool
    public var docScanSourceImage: UIImage?
    public var docScanPreviewImage: UIImage?
    public var docScanOptions: DocumentScanOptions

    public var isPhotoboothMode: Bool {
        get { captureMode == .photobooth }
        set {
            captureMode = newValue ? .photobooth : (captureMode == .photobooth ? .single : captureMode)
        }
    }

    public init(
        sourceImage: UIImage? = nil,
        ditheringAlgorithm: DitheringAlgorithm = .atkinson,
        adjustments: ImageAdjustmentOptions = .init(),
        caption: String = "",
        showBorderFrame: Bool = true,
        previewImage: UIImage? = nil,
        photoboothImages: [UIImage] = [],
        isPhotoboothMode: Bool = false,
        showSprockets: Bool = true,
        captureMode: PhotoCaptureMode? = nil,
        docScanSourceImage: UIImage? = nil,
        docScanPreviewImage: UIImage? = nil,
        docScanOptions: DocumentScanOptions = .init()
    ) {
        self.sourceImage = sourceImage
        self.ditheringAlgorithm = ditheringAlgorithm
        self.adjustments = adjustments
        self.caption = caption
        self.showBorderFrame = showBorderFrame
        self.previewImage = previewImage
        self.photoboothImages = photoboothImages
        self.captureMode = captureMode ?? (isPhotoboothMode ? .photobooth : .single)
        self.showSprockets = showSprockets
        self.docScanSourceImage = docScanSourceImage
        self.docScanPreviewImage = docScanPreviewImage
        self.docScanOptions = docScanOptions
    }

    public static func == (lhs: PhotoPrintModel, rhs: PhotoPrintModel) -> Bool {
        lhs.sourceImage.map(ObjectIdentifier.init) == rhs.sourceImage.map(ObjectIdentifier.init)
            && lhs.ditheringAlgorithm == rhs.ditheringAlgorithm
            && lhs.adjustments == rhs.adjustments
            && lhs.caption == rhs.caption
            && lhs.showBorderFrame == rhs.showBorderFrame
            && lhs.previewImage.map(ObjectIdentifier.init) == rhs.previewImage.map(ObjectIdentifier.init)
            && lhs.photoboothImages.map(ObjectIdentifier.init) == rhs.photoboothImages.map(ObjectIdentifier.init)
            && lhs.captureMode == rhs.captureMode
            && lhs.showSprockets == rhs.showSprockets
            && lhs.docScanSourceImage.map(ObjectIdentifier.init) == rhs.docScanSourceImage.map(ObjectIdentifier.init)
            && lhs.docScanPreviewImage.map(ObjectIdentifier.init) == rhs.docScanPreviewImage.map(ObjectIdentifier.init)
            && lhs.docScanOptions == rhs.docScanOptions
    }
}

public struct QRLabelModel: Equatable, Sendable {
    public enum LabelKind: String, CaseIterable, Identifiable, Sendable {
        case wifi
        case url
        case text
        case vcard
        case barcode

        public var id: String { rawValue }

        public var title: String {
            title(for: .english)
        }

        public func title(for language: AppLanguage) -> String {
            switch self {
            case .wifi:
                return L10n.pick(en: "Wi-Fi", de: "WLAN", ru: "Wi-Fi", language: language)
            case .url:
                return L10n.pick(en: "URL", de: "URL", ru: "URL", language: language)
            case .text:
                return L10n.pick(en: "Text", de: "Text", ru: "Текст", language: language)
            case .vcard:
                return L10n.pick(en: "Contact", de: "Kontakt", ru: "Контакт", language: language)
            case .barcode:
                return L10n.pick(en: "Barcode", de: "Barcode", ru: "Штрихкод", language: language)
            }
        }

        public var systemImage: String {
            switch self {
            case .wifi:
                return "wifi"
            case .url:
                return "link"
            case .text:
                return "text.alignleft"
            case .vcard:
                return "person.crop.square"
            case .barcode:
                return "barcode"
            }
        }
    }

    public var kind: LabelKind
    public var headline: String
    public var subtitle: String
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
        kind: LabelKind = .wifi,
        headline: String = "GUEST WI-FI",
        subtitle: String = "Scan to connect instantly",
        wifiSSID: String = "GlassPrint-Guest",
        wifiPassword: String = "thermal2026",
        wifiSecurity: WiFiSecurityType = .wpa,
        wifiHidden: Bool = false,
        textOrURL: String = "https://github.com/star-glower",
        vcardName: String = "Alex Morgan",
        vcardOrg: String = "GlassPrint Studio",
        vcardPhone: String = "+1-555-0142",
        vcardEmail: String = "hello@glassprint.local",
        vcardWebsite: String = "https://github.com/star-glower",
        barcodePayload: String = "GLASSPRINT-01",
        barcodeSymbology: BarcodeSymbology = .code128,
        footer: String = "Enjoy your stay"
    ) {
        self.kind = kind
        self.headline = headline
        self.subtitle = subtitle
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

    public var resolvedQRPayload: String? {
        switch kind {
        case .wifi:
            let trimmedSSID = wifiSSID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedSSID.isEmpty else { return nil }
            return QRAndBarcodeBuilder.wifiPayload(
                ssid: trimmedSSID,
                password: wifiPassword,
                security: wifiSecurity,
                isHidden: wifiHidden
            )
        case .url, .text:
            let trimmed = textOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .vcard:
            let name = vcardName.trimmingCharacters(in: .whitespacesAndNewlines)
            let phone = vcardPhone.trimmingCharacters(in: .whitespacesAndNewlines)
            let email = vcardEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty || !phone.isEmpty || !email.isEmpty else { return nil }
            return QRAndBarcodeBuilder.vCardPayload(
                fullName: name,
                organization: vcardOrg.trimmingCharacters(in: .whitespacesAndNewlines),
                phone: phone,
                email: email,
                website: vcardWebsite.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        case .barcode:
            return nil
        }
    }

    public var resolvedBarcodePayload: String? {
        guard kind == .barcode else { return nil }
        let trimmed = barcodePayload.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func defaultModel(for language: AppLanguage) -> QRLabelModel {
        switch language {
        case .english:
            return QRLabelModel()
        case .german:
            return QRLabelModel(
                headline: "GÄSTE-WLAN",
                subtitle: "Scannen zum Verbinden",
                wifiSSID: "GlassPrint-Gast",
                wifiPassword: "thermal2026",
                vcardName: "Anna Müller",
                vcardOrg: "GlassPrint Studio",
                vcardEmail: "hallo@glassprint.local",
                footer: "Willkommen!"
            )
        case .russian:
            return QRLabelModel(
                headline: "ГОСТЕВОЙ WI-FI",
                subtitle: "Сканируйте для входа",
                wifiSSID: "GlassPrint-Guest",
                wifiPassword: "thermal2026",
                vcardName: "Алексей Смирнов",
                vcardOrg: "Студия GlassPrint",
                vcardEmail: "hello@glassprint.local",
                footer: "Добро пожаловать!"
            )
        }
    }
}

public struct DrawingPrintModel: Equatable, Sendable {
    public var title: String
    public var renderedBitmap: MonochromeBitmap?
    public var previewImage: UIImage?

    public init(
        title: String = "Quick Doodle",
        renderedBitmap: MonochromeBitmap? = nil,
        previewImage: UIImage? = nil
    ) {
        self.title = title
        self.renderedBitmap = renderedBitmap
        self.previewImage = previewImage
    }

    public static func == (lhs: DrawingPrintModel, rhs: DrawingPrintModel) -> Bool {
        lhs.title == rhs.title
            && lhs.renderedBitmap == rhs.renderedBitmap
            && lhs.previewImage.map(ObjectIdentifier.init) == rhs.previewImage.map(ObjectIdentifier.init)
    }

    public static func defaultModel(for language: AppLanguage) -> DrawingPrintModel {
        DrawingPrintModel(
            title: L10n.pick(
                en: "Quick Doodle",
                de: "Kurze Skizze",
                ru: "Быстрый набросок",
                language: language
            )
        )
    }
}

public struct PuzzleEditorModel: Equatable, Sendable {
    public var kind: PuzzleKind
    public var difficulty: PuzzleDifficulty
    public var theme: WordSearchTheme
    public var customWordsText: String
    public var includeSolution: Bool
    public var currentPuzzle: GeneratedPuzzle

    public init(
        kind: PuzzleKind = .sudoku4x4,
        difficulty: PuzzleDifficulty = .medium,
        theme: WordSearchTheme = .coffee,
        customWordsText: String = "",
        includeSolution: Bool = true,
        currentPuzzle: GeneratedPuzzle? = nil
    ) {
        self.kind = kind
        self.difficulty = difficulty
        self.theme = theme
        self.customWordsText = customWordsText
        self.includeSolution = includeSolution
        if let currentPuzzle {
            self.currentPuzzle = currentPuzzle
        } else {
            let parsedWords = customWordsText
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            self.currentPuzzle = ThermalPuzzleEngine.generate(
                kind: kind,
                difficulty: difficulty,
                theme: theme,
                customWords: parsedWords,
                paperWidth: .mm80,
                seed: 42
            )
        }
    }
}

public struct CalendarFunEditorModel: Equatable, Sendable {
    public var kind: CalendarFunKind
    public var year: Int
    public var month: Int
    public var calendarTitle: String
    public var includeNotesLines: Bool
    public var weekTitle: String
    public var billSplit: BillSplitInput
    public var currentFortune: FortuneSlip
    public var triviaCard: TriviaCard
    public var includeAnswerFold: Bool
    public var wouldYouRather: ConversationPrompt

    public init(
        kind: CalendarFunKind = .monthCalendar,
        year: Int? = nil,
        month: Int? = nil,
        calendarTitle: String = "MONTHLY PLAN",
        includeNotesLines: Bool = true,
        weekTitle: String = "THIS WEEK",
        billSplit: BillSplitInput = BillSplitInput(),
        currentFortune: FortuneSlip = ThermalCalendarEngine.randomFortune(seed: 2026),
        triviaCard: TriviaCard = ThermalCalendarEngine.generateTrivia(seed: 2026, language: .english),
        includeAnswerFold: Bool = true,
        wouldYouRather: ConversationPrompt = ThermalCalendarEngine.generateWouldYouRather(seed: 2026, language: .english)
    ) {
        let components = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date())
        self.kind = kind
        self.year = year ?? components.year ?? 2026
        self.month = month ?? components.month ?? 1
        self.calendarTitle = calendarTitle
        self.includeNotesLines = includeNotesLines
        self.weekTitle = weekTitle
        self.billSplit = billSplit
        self.currentFortune = currentFortune
        self.triviaCard = triviaCard
        self.includeAnswerFold = includeAnswerFold
        self.wouldYouRather = wouldYouRather
    }
}

public struct ImportedFileModel: Equatable, Sendable {
    public enum FileKind: String, Sendable {
        case pdf
        case text
    }

    public var kind: FileKind?
    public var fileName: String
    public var textContent: String
    public var pdfData: Data?
    public var pdfPageCount: Int
    public var startPage: Int
    public var endPage: Int
    public var dithering: DitheringAlgorithm
    public var includeHeader: Bool
    public var includeTimestamp: Bool
    public var previewImage: UIImage?

    public init(
        kind: FileKind? = nil,
        fileName: String = "",
        textContent: String = "",
        pdfData: Data? = nil,
        pdfPageCount: Int = 0,
        startPage: Int = 1,
        endPage: Int = 1,
        dithering: DitheringAlgorithm = .threshold,
        includeHeader: Bool = true,
        includeTimestamp: Bool = false,
        previewImage: UIImage? = nil
    ) {
        self.kind = kind
        self.fileName = fileName
        self.textContent = textContent
        self.pdfData = pdfData
        self.pdfPageCount = pdfPageCount
        self.startPage = startPage
        self.endPage = endPage
        self.dithering = dithering
        self.includeHeader = includeHeader
        self.includeTimestamp = includeTimestamp
        self.previewImage = previewImage
    }

    public static func == (lhs: ImportedFileModel, rhs: ImportedFileModel) -> Bool {
        lhs.kind == rhs.kind
            && lhs.fileName == rhs.fileName
            && lhs.textContent == rhs.textContent
            && lhs.pdfData == rhs.pdfData
            && lhs.pdfPageCount == rhs.pdfPageCount
            && lhs.startPage == rhs.startPage
            && lhs.endPage == rhs.endPage
            && lhs.dithering == rhs.dithering
            && lhs.includeHeader == rhs.includeHeader
            && lhs.includeTimestamp == rhs.includeTimestamp
            && lhs.previewImage.map(ObjectIdentifier.init) == rhs.previewImage.map(ObjectIdentifier.init)
    }
}
