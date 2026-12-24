import SwiftUI

/// GlassPrint application entry point.
@main
public struct GlassPrintApp: App {
    @State private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some Scene {
        WindowGroup {
            PrintStudioView()
                .environment(appState)
                .environment(\.appLanguage, appState.settings.appLanguage)
                .environment(\.locale, Locale(identifier: appState.settings.appLanguage.localeIdentifier))
                .onOpenURL { url in
                    appState.handleIncomingURL(url)
                }
                .task {
                    await appState.consumePendingSharedPayloadIfNeeded()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task {
                            await appState.consumePendingSharedPayloadIfNeeded()
                        }
                    }
                }
        }
    }
}
