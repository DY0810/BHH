import SwiftUI

/// A clean white card with subtle border — matching the reference design's card style.
struct BHHCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(BHHTheme.Spacing.lg)
            .background(BHHTheme.Colors.backgroundPrimary)
            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
            .overlay(
                RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                    .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
            )
    }
}

/// A highlight card with accent-tinted background (used for nearest barber / special callouts).
struct BHHHighlightCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(BHHTheme.Spacing.lg)
            .background(BHHTheme.Colors.accentLight)
            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
    }
}

#Preview("BHHCard") {
    VStack(spacing: 16) {
        BHHCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Sam's Barbershop")
                    .font(BHHTheme.Typography.headline)
                Text("Downtown - 0.3 mi")
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        BHHHighlightCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Nearest barber")
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.textOnAccentSecondary)
                    Text("King Cuts")
                        .font(BHHTheme.Typography.headline)
                }
                Spacer()
                Image(systemName: "scissors")
                    .font(.title2)
            }
        }
    }
    .padding()
    .background(BHHTheme.Colors.backgroundSecondary)
}
