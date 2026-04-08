import SwiftUI

// MARK: - Design Tokens
// Clean, minimal black/white palette inspired by Squire barber app.
// Black CTAs, blue accent links, gold score badges for brand identity.
// All colors are adaptive — they respond to light/dark mode automatically.

enum BHHTheme {

    // MARK: Colors

    enum Colors {
        /// Gold accent — used only for score badges and brand highlights
        static let accent = Color(hex: 0xF5C518)

        /// Blue link color — used for tappable text links (matching reference)
        static let link = Color(hex: 0x007AFF)

        /// Primary CTA color — black buttons (matching reference)
        static let ctaPrimary = Color.adaptive(light: 0x1A1A1A, dark: 0xF5F5F5)

        /// Primary text — near-black in light, near-white in dark
        static let textPrimary = Color.adaptive(light: 0x1A1A1A, dark: 0xF5F5F5)

        /// Secondary text — metadata, timestamps, captions
        static let textSecondary = Color.adaptive(light: 0x8E8E93, dark: 0xA0A0A5)

        /// Tertiary text — very subtle labels
        static let textTertiary = Color.adaptive(light: 0xAEAEB2, dark: 0x6C6C70)

        /// Card/content backgrounds — clean white
        static let backgroundPrimary = Color.adaptive(light: 0xFFFFFF, dark: 0x1C1C1E)

        /// Section/page backgrounds — subtle off-white
        static let backgroundSecondary = Color.adaptive(light: 0xF2F2F7, dark: 0x000000)

        /// Card borders and dividers
        static let border = Color.adaptive(light: 0xE5E5EA, dark: 0x38383A)

        /// Subtle card shadow color
        static let shadow = Color.black.opacity(0.06)

        /// Success green for positive states
        static let success = Color(hex: 0x34C759)

        /// Destructive red
        static let destructive = Color(hex: 0xFF3B30)

        /// Warning/neutral orange
        static let warning = Color(hex: 0xFF9500)

        /// Shimmer highlight for skeleton loaders
        static let shimmer = Color.adaptive(light: 0xE8E8ED, dark: 0x2C2C2E)

        /// Lighter accent for subtle backgrounds
        static let accentLight = Color.adaptive(light: 0xFFF8DC, dark: 0x3D3008)

        // MARK: On-Dark (text on black CTA buttons / selected states)

        /// Text on black/dark backgrounds
        static let textOnDark = Color.adaptive(light: 0xFFFFFF, dark: 0x1A1A1A)

        /// Text on accent background (e.g., score badges on gold)
        static let textOnAccent = Color(hex: 0x1A1A1A)

        /// Secondary text on accent background
        static let textOnAccentSecondary = Color(hex: 0x1A1A1A, opacity: 0.65)

        /// Tertiary/decorative on accent background
        static let textOnAccentTertiary = Color(hex: 0x1A1A1A, opacity: 0.35)
    }

    // MARK: Typography

    enum Typography {
        /// Hero heading — large bold (reference: "It's time to book your next haircut")
        static let hero = Font.system(size: 34, weight: .bold, design: .default)

        /// Large screen titles
        static let largeTitle = Font.system(size: 28, weight: .bold, design: .default)

        /// Section headings
        static let title = Font.system(size: 22, weight: .bold, design: .default)

        /// Card titles, barber names
        static let headline = Font.system(size: 17, weight: .semibold, design: .default)

        /// Subtitles, shop names
        static let subheadline = Font.system(size: 15, weight: .medium, design: .default)

        /// Body text
        static let body = Font.system(size: 15, weight: .regular, design: .default)

        /// Small labels, metadata, timestamps
        static let caption = Font.system(size: 13, weight: .regular, design: .default)

        /// Very small labels
        static let caption2 = Font.system(size: 11, weight: .regular, design: .default)

        /// Pill button text (NEARBY, SEARCH — uppercase style)
        static let pillButton = Font.system(size: 12, weight: .semibold, design: .default)

        /// Bold numbers for scores
        static let score = Font.system(size: 20, weight: .bold, design: .rounded)

        /// Large score display
        static let scoreHero = Font.system(size: 48, weight: .heavy, design: .rounded)
    }

    // MARK: Spacing

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 48
    }

    // MARK: Corner Radius

    enum Radius {
        /// Small elements (buttons, inputs)
        static let sm: CGFloat = 8

        /// Cards
        static let md: CGFloat = 16

        /// Large cards, sheets
        static let lg: CGFloat = 24

        /// Pills, badges
        static let pill: CGFloat = 50
    }

    // MARK: Shadows

    enum Shadow {
        static let card = ShadowStyle(color: Colors.shadow, radius: 8, x: 0, y: 2)
        static let elevated = ShadowStyle(color: Color.black.opacity(0.10), radius: 16, x: 0, y: 4)
    }

    // MARK: Icon Sizes

    enum IconSize {
        static let sm: CGFloat = 16
        static let md: CGFloat = 24
        static let lg: CGFloat = 32
        static let xl: CGFloat = 48
    }

    // MARK: Avatar Sizes

    enum AvatarSize {
        static let sm: CGFloat = 32
        static let md: CGFloat = 44
        static let lg: CGFloat = 64
        static let xl: CGFloat = 96
    }
}

// MARK: - Shadow Style

struct ShadowStyle {
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat
}

// MARK: - Color Extensions

extension Color {
    init(hex: UInt, opacity: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }

    /// Creates an adaptive color that switches between light and dark mode values.
    static func adaptive(light: UInt, dark: UInt) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1.0
            )
        })
    }
}

// MARK: - View Modifiers

extension View {
    func bhhShadow(_ style: ShadowStyle = BHHTheme.Shadow.card) -> some View {
        modifier(AdaptiveShadowModifier(style: style))
    }

    /// Adds a press-scale animation to any tappable element (0.97 scale on press).
    func pressAnimation() -> some View {
        buttonStyle(PressAnimationStyle())
    }

    /// Staggered fade-in entrance for list items. Delay is clamped to 0.4s max.
    func staggeredAppear(index: Int, isVisible: Bool) -> some View {
        self
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 12)
            .animation(
                .spring(duration: 0.35).delay(min(Double(index) * 0.04, 0.4)),
                value: isVisible
            )
    }

    /// Pill chip style — outlined by default, black fill when selected (matching reference).
    func pillChip(isSelected: Bool = false) -> some View {
        self
            .font(BHHTheme.Typography.pillButton)
            .padding(.horizontal, BHHTheme.Spacing.lg)
            .padding(.vertical, BHHTheme.Spacing.sm + 2)
            .foregroundStyle(isSelected ? BHHTheme.Colors.textOnDark : BHHTheme.Colors.textPrimary)
            .background(isSelected ? BHHTheme.Colors.ctaPrimary : .clear)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? .clear : BHHTheme.Colors.border, lineWidth: 1)
            )
    }

    /// Glass chip/tag style — used for specialty tags, filter chips, etc.
    func glassChip(isSelected: Bool = false) -> some View {
        self
            .font(BHHTheme.Typography.caption)
            .fontWeight(.medium)
            .padding(.horizontal, BHHTheme.Spacing.md)
            .padding(.vertical, BHHTheme.Spacing.sm)
            .foregroundStyle(isSelected ? BHHTheme.Colors.textOnDark : BHHTheme.Colors.textSecondary)
            .background(isSelected ? BHHTheme.Colors.ctaPrimary : BHHTheme.Colors.backgroundPrimary)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? .clear : BHHTheme.Colors.border, lineWidth: 0.5)
            )
    }

    /// Glass input field style — used for text fields and text editors.
    func glassInputField() -> some View {
        self
            .padding(BHHTheme.Spacing.lg)
            .background(BHHTheme.Colors.backgroundPrimary)
            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
            .overlay(
                RoundedRectangle(cornerRadius: BHHTheme.Radius.sm)
                    .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
            )
    }

    /// Glass score card style — used for dual score display.
    func glassScoreCard() -> some View {
        self
            .frame(maxWidth: .infinity)
            .padding(.vertical, BHHTheme.Spacing.lg)
            .padding(.horizontal, BHHTheme.Spacing.md)
            .background(BHHTheme.Colors.backgroundPrimary)
            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
            .overlay(
                RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                    .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
            )
    }
}

/// Hides shadow in dark mode.
struct AdaptiveShadowModifier: ViewModifier {
    let style: ShadowStyle
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.shadow(
            color: colorScheme == .dark ? .clear : style.color,
            radius: colorScheme == .dark ? 0 : style.radius,
            x: style.x,
            y: style.y
        )
    }
}

// MARK: - Press Animation Button Style

/// Provides subtle scale + opacity feedback on button press (150ms spring).
struct PressAnimationStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.spring(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Haptics

@MainActor
enum BHHHaptics {
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let notification = UINotificationFeedbackGenerator()
    private static let selection = UISelectionFeedbackGenerator()

    static func tap() { medium.impactOccurred() }
    static func lightTap() { light.impactOccurred() }
    static func success() { notification.notificationOccurred(.success) }
    static func error() { notification.notificationOccurred(.error) }
    static func select() { selection.selectionChanged() }
}
