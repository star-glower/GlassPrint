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

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .note:
            return "Note"
        case .photo:
            return "Photo"
        case .qrLabel:
            return "QR/Label"
        case .templates:
            return "Templates"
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
}

public struct PhotoPrintModel: Equatable, Sendable {
    public var sourceImage: UIImage?
    public var ditheringAlgorithm: DitheringAlgorithm
    public var adjustments: ImageAdjustmentOptions
    public var caption: String
    public var showBorderFrame: Bool
    public var previewImage: UIImage?

    public init(
        sourceImage: UIImage? = nil,
        ditheringAlgorithm: DitheringAlgorithm = .atkinson,
        adjustments: ImageAdjustmentOptions = .init(),
        caption: String = "",
        showBorderFrame: Bool = true,
        previewImage: UIImage? = nil
    ) {
        self.sourceImage = sourceImage
        self.ditheringAlgorithm = ditheringAlgorithm
        self.adjustments = adjustments
        self.caption = caption
        self.showBorderFrame = showBorderFrame
        self.previewImage = previewImage
    }

    public static func == (lhs: PhotoPrintModel, rhs: PhotoPrintModel) -> Bool {
        lhs.sourceImage.map(ObjectIdentifier.init) == rhs.sourceImage.map(ObjectIdentifier.init)
            && lhs.ditheringAlgorithm == rhs.ditheringAlgorithm
            && lhs.adjustments == rhs.adjustments
            && lhs.caption == rhs.caption
            && lhs.showBorderFrame == rhs.showBorderFrame
            && lhs.previewImage.map(ObjectIdentifier.init) == rhs.previewImage.map(ObjectIdentifier.init)
    }
}

public struct QRLabelModel: Equatable, Sendable {
    public enum LabelKind: String, CaseIterable, Identifiable, Sendable {
        case wifi
        case url
        case text
        case barcode

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .wifi:
                return "Wi-Fi"
            case .url:
                return "URL"
            case .text:
                return "Text"
            case .barcode:
                return "Barcode"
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
        case .barcode:
            return nil
        }
    }

    public var resolvedBarcodePayload: String? {
        guard kind == .barcode else { return nil }
        let trimmed = barcodePayload.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
