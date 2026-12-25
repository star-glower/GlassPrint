import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

#if canImport(VisionKit) && canImport(UIKit)
import VisionKit

/// SwiftUI wrapper around VisionKit's `VNDocumentCameraViewController` for scanning receipts and notes.
public struct DocumentScannerView: UIViewControllerRepresentable {
    public static var isSupported: Bool {
        VNDocumentCameraViewController.isSupported
    }

    private let onScan: ([UIImage]) -> Void
    private let onCancel: () -> Void
    private let onFailure: (Error) -> Void

    public init(
        onScan: @escaping ([UIImage]) -> Void,
        onCancel: @escaping () -> Void,
        onFailure: @escaping (Error) -> Void
    ) {
        self.onScan = onScan
        self.onCancel = onCancel
        self.onFailure = onFailure
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onScan: onScan, onCancel: onCancel, onFailure: onFailure)
    }

    public func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    public func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    @MainActor
    public final class Coordinator: NSObject, @MainActor VNDocumentCameraViewControllerDelegate {
        private let onScan: ([UIImage]) -> Void
        private let onCancel: () -> Void
        private let onFailure: (Error) -> Void

        init(
            onScan: @escaping ([UIImage]) -> Void,
            onCancel: @escaping () -> Void,
            onFailure: @escaping (Error) -> Void
        ) {
            self.onScan = onScan
            self.onCancel = onCancel
            self.onFailure = onFailure
        }

        public func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFinishWith scan: VNDocumentCameraScan
        ) {
            var pages: [UIImage] = []
            pages.reserveCapacity(scan.pageCount)
            for index in 0..<scan.pageCount {
                pages.append(scan.imageOfPage(at: index))
            }
            onScan(pages)
        }

        public func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            onCancel()
        }

        public func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFailWithError error: Error
        ) {
            onFailure(error)
        }
    }
}
#elseif canImport(UIKit)
/// Fallback stub for environments without VisionKit support.
public struct DocumentScannerView: View {
    public static var isSupported: Bool { false }

    private let onCancel: () -> Void

    public init(
        onScan: @escaping ([UIImage]) -> Void,
        onCancel: @escaping () -> Void,
        onFailure: @escaping (Error) -> Void
    ) {
        self.onCancel = onCancel
    }

    public var body: some View {
        EmptyView()
            .onAppear {
                onCancel()
            }
    }
}
#else
/// Non-UIKit fallback stub.
public struct DocumentScannerView: View {
    public static var isSupported: Bool { false }

    public init(
        onScan: @escaping ([Any]) -> Void,
        onCancel: @escaping () -> Void,
        onFailure: @escaping (Error) -> Void
    ) {}

    public var body: some View {
        EmptyView()
    }
}
#endif
