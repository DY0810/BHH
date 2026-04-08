import SwiftUI

struct RateTabView: View {
    @State private var viewModel = RatingViewModel()
    @State private var selectedBarber: Barber?
    @State private var allBarbers: [Barber] = []
    @State private var hasAppeared = false
    @State private var toast: BHHToast?

    private let service = SupabaseService.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xxl) {
                // Hero heading
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
                    Text("Rate a Barber")
                        .font(BHHTheme.Typography.hero)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)

                    Text("Tap a barber to rate them on a 0\u{2013}10 scale")
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }
                .padding(.horizontal, BHHTheme.Spacing.xl)

                // Barbers available to rate
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                        Text("Visited Recently?")
                            .font(BHHTheme.Typography.title)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                        Text("Select a barber to rate")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)

                    if allBarbers.isEmpty && !viewModel.isLoading {
                        Text("No barbers found")
                            .font(BHHTheme.Typography.body)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                            .padding(.horizontal, BHHTheme.Spacing.lg)
                    }

                    LazyVStack(spacing: BHHTheme.Spacing.sm) {
                        ForEach(Array(allBarbers.enumerated()), id: \.element.id) { index, barber in
                            Button {
                                BHHHaptics.lightTap()
                                selectedBarber = barber
                            } label: {
                                rateBarberRow(barber)
                            }
                            .pressAnimation()
                            .padding(.horizontal, BHHTheme.Spacing.lg)
                            .staggeredAppear(index: index, isVisible: hasAppeared)
                        }
                    }
                }

                // Your ranked list
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                    HStack {
                        VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                            Text("Your Rankings")
                                .font(BHHTheme.Typography.title)
                                .foregroundStyle(BHHTheme.Colors.textPrimary)
                            Text("Personal leaderboard")
                                .font(BHHTheme.Typography.caption)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                        }
                        Spacer()
                        Text("\(viewModel.rankings.count) rated")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.link)
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)

                    if viewModel.rankings.isEmpty && !viewModel.isLoading {
                        VStack(spacing: BHHTheme.Spacing.md) {
                            Image(systemName: "list.number")
                                .font(.system(size: 32))
                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                            Text("Rate barbers to build your personal rankings")
                                .font(BHHTheme.Typography.body)
                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, BHHTheme.Spacing.xxl)
                    }

                    LazyVStack(spacing: BHHTheme.Spacing.sm) {
                        ForEach(viewModel.rankings) { ranked in
                            rankedBarberRow(ranked: ranked)
                                .padding(.horizontal, BHHTheme.Spacing.lg)
                        }
                    }
                }
            }
            .padding(.top, BHHTheme.Spacing.lg)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationTitle("Rate")
        .refreshable {
            async let loadRankings: () = viewModel.loadRankings()
            async let loadBarbers: () = fetchAllBarbers()
            _ = await (loadRankings, loadBarbers)
        }
        .overlay {
            if viewModel.isLoading && allBarbers.isEmpty {
                VStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(0..<3, id: \.self) { _ in
                        BarberRowSkeleton()
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
                .padding(.top, BHHTheme.Spacing.xxxl * 2 + BHHTheme.Spacing.xl)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .task {
            withAnimation(.spring(duration: 0.35).delay(0.1)) { hasAppeared = true }
            async let loadRankings: () = viewModel.loadRankings()
            async let loadBarbers: () = fetchAllBarbers()
            _ = await (loadRankings, loadBarbers)
        }
        .sheet(item: $selectedBarber, onDismiss: {
            Task { await viewModel.loadRankings() }
        }) { barber in
            RatingFlowView(barber: barber, viewModel: viewModel)
        }
        .bhhToast(item: $toast)
    }

    private func fetchAllBarbers() async {
        do {
            allBarbers = try await service.fetchAllBarbers()
        } catch {
            toast = BHHToast(text: "Couldn't load barbers. Pull to retry.", style: .error)
        }
    }

    private func rateBarberRow(_ barber: Barber) -> some View {
        BHHCard {
            HStack(spacing: BHHTheme.Spacing.md) {
                AvatarView(url: barber.photoURL, size: BHHTheme.AvatarSize.md)

                VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                    Text(barber.name)
                        .font(BHHTheme.Typography.headline)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                    Text(barber.shopName)
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(BHHTheme.Colors.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rankedBarberRow(ranked: RankedBarber) -> some View {
        BHHCard {
            HStack(spacing: BHHTheme.Spacing.md) {
                Text("#\(ranked.rank)")
                    .font(BHHTheme.Typography.score)
                    .foregroundStyle(ranked.rank <= 3 ? BHHTheme.Colors.accent : BHHTheme.Colors.textTertiary)
                    .frame(width: 36)

                AvatarView(
                    url: ranked.barberPhotoUrl.flatMap { URL(string: $0) },
                    size: BHHTheme.AvatarSize.sm
                )

                VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                    Text(ranked.barberName)
                        .font(BHHTheme.Typography.subheadline)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                    if let shopName = ranked.barberShopName {
                        Text(shopName)
                            .font(BHHTheme.Typography.caption2)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)
                    }
                }

                Spacer()

                ScoreBadge(score: ranked.score)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    NavigationStack {
        RateTabView()
    }
}
