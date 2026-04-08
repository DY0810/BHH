import SwiftUI

/// Circular icon button (48pt) with border — matching the reference design's action buttons.
struct ActionButton: View {
    let icon: String
    let label: String?
    let action: () -> Void

    init(icon: String, label: String? = nil, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    var body: some View {
        Button {
            BHHHaptics.lightTap()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(BHHTheme.Colors.textPrimary)
                .frame(width: BHHTheme.IconSize.xl, height: BHHTheme.IconSize.xl)
                .background(BHHTheme.Colors.backgroundPrimary)
                .clipShape(Circle())
                .overlay(
                    Circle().strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
                )
        }
        .pressAnimation()
        .accessibilityLabel(label ?? icon)
    }
}

/// Primary CTA button — full-width, black background matching the reference design's
/// "Book now" / "Book with Apple Pay" buttons.
struct BHHButton: View {
    let title: String
    let style: ButtonVariant
    let action: () -> Void

    enum ButtonVariant {
        case primary   // Black background, white text (matching reference)
        case secondary // White background, black text, bordered
        case text      // No background, blue link text
    }

    var body: some View {
        Button {
            BHHHaptics.tap()
            action()
        } label: {
            Text(title)
                .font(BHHTheme.Typography.headline)
                .foregroundStyle(foregroundColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, BHHTheme.Spacing.md + 2)
                .background(backgroundColor)
                .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
                .overlay(
                    RoundedRectangle(cornerRadius: BHHTheme.Radius.sm)
                        .strokeBorder(borderColor, lineWidth: style == .secondary ? 1 : 0)
                )
        }
        .pressAnimation()
    }

    private var foregroundColor: Color {
        switch style {
        case .primary: BHHTheme.Colors.textOnDark
        case .secondary: BHHTheme.Colors.textPrimary
        case .text: BHHTheme.Colors.link
        }
    }

    private var backgroundColor: Color {
        switch style {
        case .primary: BHHTheme.Colors.ctaPrimary
        case .secondary: BHHTheme.Colors.backgroundPrimary
        case .text: .clear
        }
    }

    private var borderColor: Color {
        switch style {
        case .secondary: BHHTheme.Colors.border
        default: .clear
        }
    }
}

#Preview("Buttons") {
    VStack(spacing: 16) {
        HStack(spacing: 12) {
            ActionButton(icon: "message.fill", label: "Message") {}
            ActionButton(icon: "phone.fill", label: "Call") {}
            ActionButton(icon: "square.and.arrow.up", label: "Share") {}
        }

        BHHButton(title: "Rate This Barber", style: .primary) {}
        BHHButton(title: "Want to Try", style: .secondary) {}
        BHHButton(title: "See All Reviews", style: .text) {}
    }
    .padding()
}
