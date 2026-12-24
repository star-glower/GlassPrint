import SwiftUI

public enum AdaptiveGlassStyle: Sendable {
    case regular
    case clear
    case prominent
}

public struct AdaptiveGlassContainer<Content: View>: View {
    private let spacing: CGFloat?
    private let content: Content

    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if #available(iOS 26.0, *) {
            if let spacing {
                GlassEffectContainer(spacing: spacing) {
                    content
                }
            } else {
                GlassEffectContainer {
                    content
                }
            }
        } else {
            content
        }
    }
}

public extension View {
    /// Applies adaptive Liquid Glass chrome on iOS 26+ with an `.ultraThinMaterial` fallback on iOS 18.
    /// Keep `interactive: false` (default) on containers that wrap child buttons so Liquid Glass
    /// gesture handling never intercepts child taps.
    func adaptiveGlassEffect(
        _ style: AdaptiveGlassStyle = .regular,
        in shape: some Shape = Capsule(),
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(
            AdaptiveGlassEffectModifier(
                style: style,
                shape: shape,
                tint: tint,
                interactive: interactive
            )
        )
    }

    func adaptiveGlassID<ID: Hashable & Sendable>(
        _ id: ID,
        in namespace: Namespace.ID
    ) -> some View {
        modifier(AdaptiveGlassIDModifier(id: id, namespace: namespace))
    }

    func adaptiveGlassButton(
        prominent: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(AdaptiveGlassButtonModifier(prominent: prominent, tint: tint))
    }
}

private struct AdaptiveGlassEffectModifier<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    let style: AdaptiveGlassStyle
    let shape: S
    let tint: Color?
    let interactive: Bool

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background {
                    shape
                        .fill(opaqueSurfaceColor)
                        .shadow(
                            color: .black.opacity(colorScheme == .dark ? 0.38 : 0.13),
                            radius: style == .clear ? 5 : 10,
                            x: 0,
                            y: 4
                        )
                        .overlay {
                            if let tint, style != .prominent {
                                shape.fill(tint.opacity(colorScheme == .dark ? 0.24 : 0.14))
                            }
                        }
                }
                .overlay {
                    shape
                        .stroke(opaqueBorderColor, lineWidth: 2.0)
                        .clipShape(shape)
                }
                .contentShape(shape)
        } else if #available(iOS 26.0, *) {
            content.glassEffect(resolvedGlass, in: shape)
        } else {
            content
                .background {
                    shape
                        .fill(fallbackMaterial)
                        .shadow(
                            color: .black.opacity(colorScheme == .dark ? 0.34 : 0.12),
                            radius: style == .clear ? 6 : 12,
                            x: 0,
                            y: style == .clear ? 3 : 5
                        )
                        .overlay {
                            fallbackTintLayer
                        }
                        .overlay {
                            shape.fill(
                                LinearGradient(
                                    colors: [
                                        .white.opacity(colorScheme == .dark ? 0.14 : 0.42),
                                        .white.opacity(0.0),
                                        .white.opacity(colorScheme == .dark ? 0.04 : 0.12)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                }
                .overlay {
                    shape
                        .stroke(
                            LinearGradient(
                                colors: specularBorderColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: style == .prominent ? 2.0 : 1.8
                        )
                        .clipShape(shape)
                }
                .contentShape(shape)
        }
    }

    @available(iOS 26.0, *)
    private var resolvedGlass: Glass {
        var glass: Glass
        switch style {
        case .regular:
            glass = .regular
            if let tint {
                glass = glass.tint(tint)
            }
        case .clear:
            glass = .clear
            if let tint {
                glass = glass.tint(tint)
            }
        case .prominent:
            glass = .regular.tint(tint ?? .accentColor)
        }

        if interactive {
            glass = glass.interactive()
        }
        return glass
    }

    private var opaqueSurfaceColor: Color {
        if style == .prominent {
            return tint ?? .accentColor
        }
        if colorScheme == .dark {
            return Color(red: 0.12, green: 0.16, blue: 0.23)
        } else {
            return Color(red: 0.97, green: 0.98, blue: 1.0)
        }
    }

    private var opaqueBorderColor: Color {
        if style == .prominent {
            return .white.opacity(0.28)
        }
        return colorScheme == .dark ? .white.opacity(0.18) : .black.opacity(0.12)
    }

    private var fallbackMaterial: Material {
        switch style {
        case .regular, .clear:
            return .ultraThinMaterial
        case .prominent:
            return .thinMaterial
        }
    }

    @ViewBuilder
    private var fallbackTintLayer: some View {
        switch style {
        case .regular:
            if let tint {
                shape.fill(tint.opacity(colorScheme == .dark ? 0.20 : 0.14))
            }
        case .clear:
            if let tint {
                shape.fill(tint.opacity(colorScheme == .dark ? 0.10 : 0.08))
            } else {
                shape.fill(.white.opacity(colorScheme == .dark ? 0.02 : 0.08))
            }
        case .prominent:
            shape.fill((tint ?? .accentColor).opacity(colorScheme == .dark ? 0.72 : 0.80))
        }
    }

    private var specularBorderColors: [Color] {
        if style == .prominent {
            return [
                .white.opacity(0.55),
                .white.opacity(0.14),
                .white.opacity(0.28)
            ]
        }
        if colorScheme == .dark {
            return [
                .white.opacity(0.32),
                .white.opacity(0.08),
                .white.opacity(0.16)
            ]
        }
        return [
            .white.opacity(0.88),
            .white.opacity(0.26),
            .black.opacity(0.08)
        ]
    }
}

private struct AdaptiveGlassIDModifier<ID: Hashable & Sendable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffectID(id, in: namespace)
        } else {
            content.matchedGeometryEffect(id: id, in: namespace)
        }
    }
}

private struct AdaptiveGlassButtonModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let prominent: Bool
    let tint: Color?

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.buttonStyle(
                AdaptiveFallbackGlassButtonStyle(
                    prominent: prominent,
                    tint: tint,
                    reduceTransparency: true
                )
            )
        } else if #available(iOS 26.0, *) {
            if prominent {
                if let tint {
                    content
                        .buttonStyle(.glassProminent)
                        .tint(tint)
                } else {
                    content.buttonStyle(.glassProminent)
                }
            } else {
                if let tint {
                    content
                        .buttonStyle(.glass)
                        .tint(tint)
                } else {
                    content.buttonStyle(.glass)
                }
            }
        } else {
            content.buttonStyle(
                AdaptiveFallbackGlassButtonStyle(
                    prominent: prominent,
                    tint: tint,
                    reduceTransparency: false
                )
            )
        }
    }
}

private struct AdaptiveFallbackGlassButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    let prominent: Bool
    let tint: Color?
    let reduceTransparency: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background {
                Group {
                    if reduceTransparency {
                        Capsule()
                            .fill(opaqueBackground)
                    } else if prominent {
                        Capsule()
                            .fill(.thinMaterial)
                            .overlay {
                                Capsule().fill((tint ?? .accentColor).opacity(0.84))
                            }
                            .overlay {
                                Capsule().fill(
                                    LinearGradient(
                                        colors: [.white.opacity(0.28), .clear],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            }
                    } else {
                        Capsule()
                            .fill(.ultraThinMaterial)
                            .overlay {
                                if let tint {
                                    Capsule().fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.12))
                                }
                            }
                    }
                }
                .shadow(
                    color: .black.opacity(colorScheme == .dark ? 0.30 : 0.12),
                    radius: configuration.isPressed ? 3 : 8,
                    x: 0,
                    y: configuration.isPressed ? 1.5 : 4
                )
            }
            .overlay {
                Capsule().strokeBorder(borderGradient, lineWidth: 0.9)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.92 : 1.0) : 0.48)
            .animation(.spring(response: 0.20, dampingFraction: 0.80), value: configuration.isPressed)
            .contentShape(Capsule())
    }

    private var foregroundColor: Color {
        if prominent {
            return .white
        }
        return tint ?? .primary
    }

    private var opaqueBackground: Color {
        if prominent {
            return tint ?? .accentColor
        }
        return colorScheme == .dark
            ? Color(red: 0.15, green: 0.19, blue: 0.27)
            : Color(red: 0.95, green: 0.97, blue: 1.0)
    }

    private var borderGradient: LinearGradient {
        if prominent {
            return LinearGradient(
                colors: [.white.opacity(0.50), .white.opacity(0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if colorScheme == .dark {
            return LinearGradient(
                colors: [.white.opacity(0.28), .white.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [.white.opacity(0.85), .black.opacity(0.10)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
