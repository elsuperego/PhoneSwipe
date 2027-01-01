import SwiftUI

enum Theme {
    // Refined darkroom palette — quiet obsidian + matte charcoal + hairline rules
    static let canvas = Color.black
    static let surface = Color(red: 0.08, green: 0.08, blue: 0.09)
    static let surfaceElevated = Color(red: 0.12, green: 0.12, blue: 0.135)
    static let hairline = Color.white.opacity(0.09)
    static let hairlineStrong = Color.white.opacity(0.16)

    // Strictly semantic accents
    static let accent = Color(red: 0.23, green: 0.51, blue: 0.96)
    static let destructive = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let keep = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let caution = Color(red: 1.0, green: 0.62, blue: 0.04)

    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.60)
    static let textTertiary = Color(white: 0.42)

    // Motion curves
    static let spring = Animation.spring(response: 0.30, dampingFraction: 0.84)
    static let snappy = Animation.spring(response: 0.22, dampingFraction: 0.88)
    static let softEase = Animation.easeInOut(duration: 0.2)

    // Radii
    static let radiusCard: CGFloat = 16
    static let radiusSheet: CGFloat = 14
    static let radiusInner: CGFloat = 10
}

struct ControlChip: View {
    let icon: String
    let title: String
    var isActive: Bool = false
    var activeColor: Color = Theme.accent

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .background(isActive ? activeColor.opacity(0.16) : Theme.surfaceElevated)
        .foregroundColor(isActive ? activeColor : Color(white: 0.88))
        .overlay(
            Capsule()
                .stroke(isActive ? activeColor.opacity(0.55) : Theme.hairline, lineWidth: 1)
        )
        .clipShape(Capsule())
    }
}

struct RemovableFilterChip: View {
    let label: String
    var color: Color = Theme.accent
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.16))
            .foregroundColor(color)
            .overlay(
                Capsule()
                    .stroke(color.opacity(0.45), lineWidth: 1)
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }
}

struct PressableScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.92
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .animation(.spring(response: 0.18, dampingFraction: 0.75), value: configuration.isPressed)
    }
}
