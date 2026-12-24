#if canImport(UIKit)
import UIKit
import SwiftUI

/// Share Sheet Action Extension (`com.apple.ui-services`) providing a direct
/// "Print with GlassPrint" menu entry for PDF and text files.
@MainActor
public final class ActionPrintViewController: UIViewController {
    private var hostingController: UIHostingController<SharePrintView>?

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let initialView = SharePrintView(
            payload: nil,
            isLoading: true,
            headerSubtitle: "Print PDF & Text to TM-m30",
            onOpenInStudio: { [weak self] payload in
                self?.openInHostApp(payload: payload)
            },
            onOpenSetup: { [weak self] in
                self?.openSetupInHostApp()
            },
            onDismiss: { [weak self] in
                self?.completeExtension()
            }
        )
        let host = UIHostingController(rootView: initialView)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.backgroundColor = .clear
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        self.hostingController = host

        Task { [weak self] in
            guard let self else { return }
            let extracted = await SharedItemExtractor.extractPayload(from: self.extensionContext)
            self.updateRootView(with: extracted)
        }
    }

    private func updateRootView(with payload: SharedAppGroupStore.SharedPrintPayload?) {
        let updated = SharePrintView(
            payload: payload,
            isLoading: false,
            headerSubtitle: "Print PDF & Text to TM-m30",
            onOpenInStudio: { [weak self] readyPayload in
                self?.openInHostApp(payload: readyPayload)
            },
            onOpenSetup: { [weak self] in
                self?.openSetupInHostApp()
            },
            onDismiss: { [weak self] in
                self?.completeExtension()
            }
        )
        hostingController?.rootView = updated
    }

    private func openInHostApp(payload: SharedAppGroupStore.SharedPrintPayload) {
        SharedAppGroupStore.savePendingPayload(payload)
        openDeepLink("glassprint://share")
    }

    private func openSetupInHostApp() {
        openDeepLink("glassprint://setup")
    }

    private func openDeepLink(_ string: String) {
        guard let deepLink = URL(string: string),
              let context = extensionContext else {
            completeExtension()
            return
        }
        context.open(deepLink) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.completeExtension()
            }
        }
    }

    private func completeExtension() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
#endif
