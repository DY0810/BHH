import SwiftUI

/// Pill-shaped status badge. Black-filled for active, outlined for inactive.
struct StatusBadge: View {
    let text: String
    let style: BadgeStyle

    enum BadgeStyle {
        /// Black-filled pill (active states)
        case active
        /// Outlined pill (completed states)
        case inactive
        /// Custom colored fill
        case custom(fill: Color, text: Color)
    }

    var body: some View {
        Text(text)
            .font(BHHTheme.Typography.caption)
            .fontWeight(.medium)
            .padding(.horizontal, BHHTheme.Spacing.md)
            .padding(.vertical, BHHTheme.Spacing.xs + 2)
            .foregroundStyle(textColor)
            .background(bgColor)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: style.isOutlined ? 1 : 0)
            )
    }

    private var textColor: Color {
        switch style {
        case .active: BHHTheme.Colors.textOnDark
        case .inactive: BHHTheme.Colors.textSecondary
        case .custom(_, let text): text
        }
    }

    private var bgColor: Color {
        switch style {
        case .active: BHHTheme.Colors.ctaPrimary
        case .inactive: .clear
        case .custom(let fill, _): fill
        }
    }

    private var borderColor: Color {
        switch style {
        case .inactive: BHHTheme.Colors.border
        default: .clear
        }
    }
}

extension StatusBadge.BadgeStyle {
    var isOutlined: Bool {
        switch self {
        case .inactive: true
        default: false
        }
    }
}

/// Score badge showing a numerical rating in a gold pill (brand accent).
struct ScoreBadge: View {
    let score: Double

    var body: some View {
        Text(String(format: "%.1f", score))
            .font(BHHTheme.Typography.score)
            .foregroundStyle(BHHTheme.Colors.textOnAccent)
            .padding(.horizontal, BHHTheme.Spacing.md)
            .padding(.vertical, BHHTheme.Spacing.xs)
            .background(BHHTheme.Colors.accent)
            .clipShape(Capsule())
            .accessibilityLabel("Score \(String(format: "%.1f", score)) out of 10")
    }
}

#Preview("Badges") {
    VStack(spacing: 12) {
        StatusBadge(text: "Available Now", style: .active)
        StatusBadge(text: "Visited", style: .inactive)
        StatusBadge(text: "Loved it!", style: .custom(fill: BHHTheme.Colors.success.opacity(0.15), text: BHHTheme.Colors.success))
        ScoreBadge(score: 8.5)
    }
    .padding()
}
