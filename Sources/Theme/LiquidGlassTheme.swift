import SwiftUI

/// Apple CarPlay Ultra / Liquid Glass visual design tokens.
enum LiquidGlass {
    static let canvas = Color(red: 0.031, green: 0.043, blue: 0.063)          // #080B10 Deep Carbon
    static let surface = Color(red: 0.075, green: 0.098, blue: 0.133)       // #131922 Frosted Dark Slate
    static let surfaceElevated = Color(red: 0.105, green: 0.137, blue: 0.184)
    static let textPrimary = Color(red: 0.961, green: 0.969, blue: 0.980)   // #F5F7FA Pure White
    static let textMuted = Color(red: 0.580, green: 0.639, blue: 0.722)     // #94A3B8 Cool Platinum
    static let iceBlue = Color(red: 0.220, green: 0.741, blue: 0.973)       // #38BDF8 Ice Blue Accent
    static let iceSoft = Color(red: 0.490, green: 0.827, blue: 0.988)       // #7DD3FC Soft Ice
    static let emerald = Color(red: 0.204, green: 0.827, blue: 0.600)       // #34D399 OK / Eco
    static let amber = Color(red: 0.961, green: 0.620, blue: 0.043)         // #F59E0B Caution
    static let crimson = Color(red: 0.937, green: 0.267, blue: 0.267)       // #EF4444 Redline / Alert

    static let hairlineGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.24),
            Color.white.opacity(0.08),
            Color.white.opacity(0.03),
            Color.white.opacity(0.14),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 24
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(LiquidGlass.surface.opacity(0.68))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 10)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 24, padding: CGFloat = 18) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}
