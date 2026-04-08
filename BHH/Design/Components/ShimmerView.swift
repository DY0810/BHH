import SwiftUI

/// Animated shimmer placeholder that mimics content shape while loading.
/// Respects `prefers-reduced-motion` by disabling animation when set.
struct ShimmerView: View {
    let width: CGFloat?
    let height: CGFloat
    let cornerRadius: CGFloat

    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(width: CGFloat? = nil, height: CGFloat = 16, cornerRadius: CGFloat = BHHTheme.Radius.sm) {
        self.width = width
        self.height = height
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(BHHTheme.Colors.shimmer)
            .frame(width: width, height: height)
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(
                            colors: [.clear, Color.adaptive(light: 0xFFFFFF, dark: 0x4A4A4E).opacity(0.3), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: geo.size.width * 0.6)
                        .offset(x: geo.size.width * phase)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                }
            }
            .onAppear {
                guard !reduceMotion, phase < 0 else { return }
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                    phase = 1.5
                }
            }
    }
}

// MARK: - Skeleton Presets

/// Card-shaped skeleton matching BHHCard's barber row layout.
struct BarberRowSkeleton: View {
    var body: some View {
        HStack(spacing: BHHTheme.Spacing.md) {
            ShimmerView(width: BHHTheme.AvatarSize.md, height: BHHTheme.AvatarSize.md, cornerRadius: BHHTheme.AvatarSize.md / 2)

            VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
                ShimmerView(width: 120, height: 14)
                ShimmerView(width: 80, height: 11)
            }

            Spacer()

            ShimmerView(width: 48, height: 28, cornerRadius: BHHTheme.Radius.pill)
        }
        .padding(BHHTheme.Spacing.lg)
        .background(BHHTheme.Colors.backgroundPrimary)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
        )
    }
}

/// Feed card skeleton matching FeedRowCardView's layout.
struct FeedCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            HStack(spacing: BHHTheme.Spacing.sm) {
                ShimmerView(width: BHHTheme.AvatarSize.sm, height: BHHTheme.AvatarSize.sm, cornerRadius: BHHTheme.AvatarSize.sm / 2)
                VStack(alignment: .leading, spacing: 4) {
                    ShimmerView(width: 100, height: 13)
                    ShimmerView(width: 50, height: 10)
                }
                Spacer()
                ShimmerView(width: 44, height: 26, cornerRadius: BHHTheme.Radius.pill)
            }

            ShimmerView(width: 150, height: 14)
            ShimmerView(width: 100, height: 11)
            ShimmerView(height: 12)
            ShimmerView(width: 200, height: 12)
        }
        .padding(BHHTheme.Spacing.lg)
        .background(BHHTheme.Colors.backgroundPrimary)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
        )
    }
}

#Preview("Skeletons") {
    VStack(spacing: 16) {
        BarberRowSkeleton()
        BarberRowSkeleton()
        FeedCardSkeleton()
    }
    .padding()
    .background(BHHTheme.Colors.backgroundSecondary)
}
