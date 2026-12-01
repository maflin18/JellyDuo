import SwiftUI

/// Wraps iOS 26/27 Liquid Glass and iPhone Duo adaptive bar modifiers
/// so they remain strictly on the floating control layer while compiling cleanly
/// across Xcode 26 and Xcode 27.1+ SDKs.
extension View {
    @ViewBuilder
    func duoBackgroundExtension() -> some View {
        if #available(iOS 26.0, *) {
            self.backgroundExtensionEffect()
        } else {
            self
        }
    }

    @ViewBuilder
    func liquidGlassControl(cornerRadius: CGFloat = 18, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    @ViewBuilder
    func liquidGlassCapsule(interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .capsule)
            } else {
                self.glassEffect(.regular, in: .capsule)
            }
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }

    @ViewBuilder
    func liquidGlassTintedCapsule(_ tint: Color, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
            } else {
                self.glassEffect(.regular.tint(tint), in: .capsule)
            }
        } else {
            self.background(tint, in: Capsule())
        }
    }

    /// Keeps navigation tabs accessible in iPhone Duo's vertical bar before toolbar actions overflow.
    @ViewBuilder
    func duoPreferTabBarCompression() -> some View {
        if #available(iOS 27.1, *) {
            self.toolbarVerticalCompressionBehavior(.prefersTabBar)
        } else {
            self
        }
    }

    /// Opts full-screen media viewers (video player, photo viewer) out of the vertical bar
    /// so playback and photography use the entire display width.
    @ViewBuilder
    func duoDisableVerticalToolbar() -> some View {
        if #available(iOS 27.1, *) {
            self.toolbarVerticalBehavior(.disabled)
        } else {
            self
        }
    }
}

struct LiquidGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}
