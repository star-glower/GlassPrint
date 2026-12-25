import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Result of inspecting the system clipboard for printable content.
public enum ClipboardDetectionResult: Sendable {
    #if canImport(UIKit)
    case image(UIImage)
    #endif
    case url(URL)
    case text(String)
    case empty
}

/// Main-actor helper for inspecting the system clipboard without triggering unnecessary reads.
@MainActor
public enum ClipboardPrintHelper {
    /// Inspects the general pasteboard in priority order: image, URL, classified string, then empty.
    public static func inspectClipboard() -> ClipboardDetectionResult {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        let pasteboard = UIPasteboard.general

        if pasteboard.hasImages, let image = pasteboard.image {
            return .image(image)
        }

        if pasteboard.hasURLs, let url = pasteboard.url {
            return .url(url)
        }

        if pasteboard.hasStrings,
           let raw = pasteboard.string,
           let classified = ClipboardDetector.classify(raw) {
            switch classified {
            case .url(let urlString):
                if let url = URL(string: urlString) {
                    return .url(url)
                }
                return .text(urlString)
            case .wifi:
                return .text(raw.trimmingCharacters(in: .whitespacesAndNewlines))
            case .multilineNote(let text), .shortText(let text):
                return .text(text)
            }
        }

        return .empty
        #else
        return .empty
        #endif
    }
}
