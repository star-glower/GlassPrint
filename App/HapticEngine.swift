import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Centralized haptic feedback helper for tactile print and UI interactions.
@MainActor
public enum HapticEngine {
    /// Triggers a light impact haptic.
    public static func impactLight() {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
        #endif
    }

    /// Triggers a medium impact haptic.
    public static func impactMedium() {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
        #endif
    }

    /// Triggers a heavy impact haptic.
    public static func impactHeavy() {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.prepare()
        generator.impactOccurred()
        #endif
    }

    /// Triggers a success notification haptic.
    public static func success() {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
        #endif
    }

    /// Triggers a warning notification haptic.
    public static func warning() {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.warning)
        #endif
    }

    /// Triggers an error notification haptic.
    public static func error() {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.error)
        #endif
    }
}
