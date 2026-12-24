#if canImport(UIKit)
import Foundation
import UIKit
import UniformTypeIdentifiers

/// Shared attachment extractor for both the Share Extension and Share Sheet Action Extension.
/// Supports PDF files, plain text & rich text files (including `.txt`, `.md`, `.rtf`, `.csv`,
/// `.log`, `.json`, `.xml`, `.yaml`, `.swift`, `.html`, `.ini`, `.cfg`), images, and web URLs.
public enum SharedItemExtractor {
    private static let pdfExtensions: Set<String> = ["pdf"]
    private static let textExtensions: Set<String> = [
        "txt", "md", "markdown", "csv", "log", "json", "xml",
        "yaml", "yml", "rtf", "swift", "html", "ini", "cfg"
    ]
    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "webp", "gif"
    ]

    /// Extracts the first printable payload from an extension context.
    @MainActor
    public static func extractPayload(
        from extensionContext: NSExtensionContext?
    ) async -> SharedAppGroupStore.SharedPrintPayload? {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            return nil
        }

        let pdfType = UTType.pdf.identifier
        let fileURLType = UTType.fileURL.identifier
        let imageType = UTType.image.identifier
        let urlType = UTType.url.identifier
        let rtfType = UTType.rtf.identifier
        let utf8TextType = UTType.utf8PlainText.identifier
        let plainTextType = UTType.plainText.identifier
        let genericTextType = UTType.text.identifier

        for item in items {
            let itemTitle = item.attributedTitle?.string.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let attachments = item.attachments else { continue }

            for provider in attachments {
                if provider.hasItemConformingToTypeIdentifier(pdfType),
                   let payload = await loadPDFPayload(
                       from: provider,
                       typeIdentifier: pdfType,
                       suggestedTitle: itemTitle
                   ) {
                    return payload
                }

                if provider.hasItemConformingToTypeIdentifier(fileURLType),
                   let payload = await loadFileURLPayload(
                       from: provider,
                       typeIdentifier: fileURLType,
                       suggestedTitle: itemTitle
                   ) {
                    return payload
                }

                if provider.hasItemConformingToTypeIdentifier(imageType),
                   let payload = await loadImagePayload(
                       from: provider,
                       typeIdentifier: imageType,
                       suggestedTitle: itemTitle
                   ) {
                    return payload
                }

                if provider.hasItemConformingToTypeIdentifier(urlType),
                   let payload = await loadURLPayload(
                       from: provider,
                       typeIdentifier: urlType,
                       suggestedTitle: itemTitle
                   ) {
                    return payload
                }

                if provider.hasItemConformingToTypeIdentifier(rtfType),
                   let payload = await loadTextPayload(
                       from: provider,
                       typeIdentifier: rtfType,
                       isRTFHint: true,
                       suggestedTitle: itemTitle
                   ) {
                    return payload
                }

                for textType in [utf8TextType, plainTextType, genericTextType] {
                    if provider.hasItemConformingToTypeIdentifier(textType),
                       let payload = await loadTextPayload(
                           from: provider,
                           typeIdentifier: textType,
                           isRTFHint: false,
                           suggestedTitle: itemTitle
                       ) {
                        return payload
                    }
                }
            }
        }

        return nil
    }

    // MARK: - Typed Loaders

    @MainActor
    private static func loadPDFPayload(
        from provider: NSItemProvider,
        typeIdentifier: String,
        suggestedTitle: String
    ) async -> SharedAppGroupStore.SharedPrintPayload? {
        do {
            let item = try await provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil)
            if let url = item as? URL {
                return payloadFromLocalPDFURL(url, suggestedTitle: suggestedTitle)
            }
            if let data = item as? Data, !data.isEmpty {
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .pdfData,
                    title: suggestedTitle.isEmpty ? "Shared PDF" : suggestedTitle,
                    binaryData: data
                )
            }
        } catch {
            return nil
        }
        return nil
    }

    @MainActor
    private static func loadFileURLPayload(
        from provider: NSItemProvider,
        typeIdentifier: String,
        suggestedTitle: String
    ) async -> SharedAppGroupStore.SharedPrintPayload? {
        do {
            let item = try await provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil)
            guard let url = resolveURL(from: item), url.isFileURL else {
                return nil
            }
            return payloadFromFileURL(url, suggestedTitle: suggestedTitle)
        } catch {
            return nil
        }
    }

    @MainActor
    private static func loadImagePayload(
        from provider: NSItemProvider,
        typeIdentifier: String,
        suggestedTitle: String
    ) async -> SharedAppGroupStore.SharedPrintPayload? {
        do {
            let item = try await provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil)
            if let image = item as? UIImage,
               let data = image.pngData() ?? image.jpegData(compressionQuality: 0.92) {
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .imageData,
                    title: suggestedTitle.isEmpty ? "Shared Photo" : suggestedTitle,
                    binaryData: data
                )
            }
            if let url = item as? URL {
                return payloadFromLocalImageURL(url, suggestedTitle: suggestedTitle)
            }
            if let data = item as? Data, !data.isEmpty {
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .imageData,
                    title: suggestedTitle.isEmpty ? "Shared Photo" : suggestedTitle,
                    binaryData: data
                )
            }
        } catch {
            return nil
        }
        return nil
    }

    @MainActor
    private static func loadURLPayload(
        from provider: NSItemProvider,
        typeIdentifier: String,
        suggestedTitle: String
    ) async -> SharedAppGroupStore.SharedPrintPayload? {
        do {
            let item = try await provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil)
            if let url = resolveURL(from: item) {
                if url.isFileURL {
                    return payloadFromFileURL(url, suggestedTitle: suggestedTitle)
                }
                let title = suggestedTitle.isEmpty ? (url.host ?? "Shared Link") : suggestedTitle
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .url,
                    title: title,
                    textContent: url.absoluteString
                )
            }
            if let text = item as? String,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .url,
                    title: suggestedTitle.isEmpty ? "Shared Link" : suggestedTitle,
                    textContent: text
                )
            }
        } catch {
            return nil
        }
        return nil
    }

    @MainActor
    private static func loadTextPayload(
        from provider: NSItemProvider,
        typeIdentifier: String,
        isRTFHint: Bool,
        suggestedTitle: String
    ) async -> SharedAppGroupStore.SharedPrintPayload? {
        do {
            let item = try await provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil)

            if let url = item as? URL {
                if url.isFileURL {
                    return payloadFromFileURL(url, suggestedTitle: suggestedTitle)
                }
                let title = suggestedTitle.isEmpty ? (url.host ?? "Shared Link") : suggestedTitle
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .url,
                    title: title,
                    textContent: url.absoluteString
                )
            }

            if let attributed = item as? NSAttributedString {
                let text = attributed.string
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .text,
                    title: suggestedTitle.isEmpty ? "Shared Text" : suggestedTitle,
                    textContent: text
                )
            }

            if let string = item as? String {
                guard !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .text,
                    title: suggestedTitle.isEmpty ? "Shared Note" : suggestedTitle,
                    textContent: string
                )
            }

            if let data = item as? Data,
               let text = decodeTextData(data, isRTF: isRTFHint),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return SharedAppGroupStore.SharedPrintPayload(
                    kind: .text,
                    title: suggestedTitle.isEmpty ? (isRTFHint ? "Shared Document.rtf" : "Shared Text") : suggestedTitle,
                    textContent: text
                )
            }
        } catch {
            return nil
        }
        return nil
    }

    // MARK: - File URL Helpers

    private static func payloadFromFileURL(
        _ url: URL,
        suggestedTitle: String
    ) -> SharedAppGroupStore.SharedPrintPayload? {
        let ext = url.pathExtension.lowercased()
        if pdfExtensions.contains(ext) {
            return payloadFromLocalPDFURL(url, suggestedTitle: suggestedTitle)
        }
        if textExtensions.contains(ext) {
            return payloadFromLocalTextURL(url, isRTF: ext == "rtf", suggestedTitle: suggestedTitle)
        }
        if imageExtensions.contains(ext) {
            return payloadFromLocalImageURL(url, suggestedTitle: suggestedTitle)
        }
        return nil
    }

    private static func payloadFromLocalPDFURL(
        _ url: URL,
        suggestedTitle: String
    ) -> SharedAppGroupStore.SharedPrintPayload? {
        guard let data = readSecurityScopedData(from: url), !data.isEmpty else {
            return nil
        }
        let fallbackName = url.lastPathComponent.isEmpty ? "Shared PDF" : url.lastPathComponent
        let title = suggestedTitle.isEmpty ? fallbackName : suggestedTitle
        return SharedAppGroupStore.SharedPrintPayload(
            kind: .pdfData,
            title: title,
            binaryData: data
        )
    }

    private static func payloadFromLocalTextURL(
        _ url: URL,
        isRTF: Bool,
        suggestedTitle: String
    ) -> SharedAppGroupStore.SharedPrintPayload? {
        guard let data = readSecurityScopedData(from: url),
              let text = decodeTextData(data, isRTF: isRTF),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let fallbackName = url.lastPathComponent.isEmpty ? "Shared Text.txt" : url.lastPathComponent
        let title = suggestedTitle.isEmpty ? fallbackName : suggestedTitle
        return SharedAppGroupStore.SharedPrintPayload(
            kind: .text,
            title: title,
            textContent: text
        )
    }

    private static func payloadFromLocalImageURL(
        _ url: URL,
        suggestedTitle: String
    ) -> SharedAppGroupStore.SharedPrintPayload? {
        guard let data = readSecurityScopedData(from: url), !data.isEmpty else {
            return nil
        }
        let fallbackName = url.lastPathComponent.isEmpty ? "Shared Photo" : url.lastPathComponent
        let title = suggestedTitle.isEmpty ? fallbackName : suggestedTitle
        return SharedAppGroupStore.SharedPrintPayload(
            kind: .imageData,
            title: title,
            binaryData: data
        )
    }

    private static func readSecurityScopedData(from url: URL) -> Data? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try? Data(contentsOf: url)
    }

    private static func decodeTextData(_ data: Data, isRTF: Bool) -> String? {
        if isRTF {
            if let attributed = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            ) {
                return attributed.string
            }
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        return String(data: data, encoding: .isoLatin1)
    }

    private static func resolveURL(from item: any NSSecureCoding) -> URL? {
        if let url = item as? URL {
            return url
        }
        if let nsURL = item as? NSURL {
            return nsURL as URL
        }
        if let data = item as? Data,
           let string = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
            return URL(string: string)
        }
        return nil
    }
}
#endif
