import SwiftUI

struct HomeView: View {
    @State private var viewModel = HomeViewModel()
    @State private var recViewModel = RecommendationViewModel()
    @State private var hasAppeared = false
    @State private var hasLoadedOnce = false
    @State private var selectedFilter: BarberListFilter?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xxl) {
                // Hero heading (matching reference: "It's time to book your next haircut")
                heroSection

                // NEARBY / SEARCH pill buttons
                pillButtons

                // Featured barber card carousel (horizontal scroll, large photos)
                barberCarousel

                // Recommended for You
                if !recViewModel.recommendations.isEmpty {
                    recommendedSection
                }

                // Recent activity
                recentActivitySection
            }
            .padding(.top, BHHTheme.Spacing.lg)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            withAnimation(.spring(duration: 0.35).delay(0.1)) { hasAppeared = true }
            async let loadHome: () = viewModel.load()
            async let loadRecs: () = recViewModel.load()
            _ = await (loadHome, loadRecs)
            hasLoadedOnce = true
        }
        .onAppear {
            guard hasLoadedOnce else { return }
            Task {
                async let loadHome: () = viewModel.load()
                async let loadRecs: () = recViewModel.load()
                _ = await (loadHome, loadRecs)
            }
        }
        .refreshable {
            hasAppeared = false
            async let loadHome: () = viewModel.load(forceRefresh: true)
            async let loadRecs: () = recViewModel.load(forceRefresh: true)
            _ = await (loadHome, loadRecs)
            withAnimation { hasAppeared = true }
        }
        .navigationDestination(item: $selectedFilter) { filter in
            FilteredBarberListView(filter: filter)
        }
    }

    // MARK: - Hero Section

    private var heroSection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            if let name = viewModel.nearestBarber?.name {
                Text("It's time to rate\nyour next barber.")
                    .font(BHHTheme.Typography.hero)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                    .padding(.horizontal, BHHTheme.Spacing.xl)

                // Nearest barber callout
                HStack(spacing: BHHTheme.Spacing.sm) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(BHHTheme.Colors.link)
                    Text("Nearest: \(name)")
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                    if let dist = viewModel.nearestBarber?.distanceMiles {
                        Text("(\(String(format: "%.1f", dist)) mi)")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.xl)
            } else {
                Text("It's time to rate\nyour next barber.")
                    .font(BHHTheme.Typography.hero)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                    .padding(.horizontal, BHHTheme.Spacing.xl)
            }
        }
    }

    // MARK: - Pill Buttons (NEARBY / SEARCH)

    private var pillButtons: some View {
        HStack(spacing: BHHTheme.Spacing.md) {
            Button {
                BHHHaptics.select()
                selectedFilter = .nearby
            } label: {
                HStack(spacing: BHHTheme.Spacing.xs) {
                    Text("NEARBY")
                    Image(systemName: "location")
                        .font(.system(size: 12))
                }
                .pillChip(isSelected: false)
            }

            Button {
                BHHHaptics.select()
                selectedFilter = .topRated
            } label: {
                HStack(spacing: BHHTheme.Spacing.xs) {
                    Text("SEARCH")
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                }
                .pillChip(isSelected: false)
            }
        }
        .padding(.horizontal, BHHTheme.Spacing.xl)
    }

    // MARK: - Barber Card Carousel

    private var barberCarousel: some View {
        Group {
            if viewModel.isLoading && viewModel.feedItems.isEmpty && viewModel.discoveredBarbers.isEmpty {
                VStack(spacing: BHHTheme.Spacing.md) {
                    ForEach(0..<2, id: \.self) { _ in
                        FeedCardSkeleton()
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
            } else if !viewModel.feedItems.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BHHTheme.Spacing.lg) {
                        ForEach(viewModel.feedItems.prefix(8)) { item in
                            NavigationLink(value: BarberNavID(id: item.barberId)) {
                                BarberShopCard(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)
                }
            } else {
                // Show discovered barbers when no feed items
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BHHTheme.Spacing.lg) {
                        ForEach(viewModel.discoveredBarbers.prefix(8)) { barber in
                            NavigationLink(value: barber) {
                                DiscoverBarberCard(barber: barber)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)
                }
            }
        }
    }

    // MARK: - Recommended Section

    private var recommendedSection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                Text("Recommended for You")
                    .font(BHHTheme.Typography.title)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                Text("Based on your taste")
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BHHTheme.Spacing.md) {
                    ForEach(recViewModel.recommendations) { rec in
                        NavigationLink(value: BarberNavID(id: rec.barberId)) {
                            RecommendedBarberCard(barber: rec)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
            }
        }
    }

    // MARK: - Recent Activity

    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            HStack {
                Text(viewModel.feedItems.isEmpty && !viewModel.discoveredBarbers.isEmpty ? "Discover Barbers" : "Recent Activity")
                    .font(BHHTheme.Typography.title)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                Spacer()
                Button {
                    selectedFilter = .topRated
                } label: {
                    Text("See all")
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.link)
                }
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)

            if viewModel.feedItems.isEmpty && !viewModel.isLoading {
                if !viewModel.discoveredBarbers.isEmpty {
                    LazyVStack(spacing: BHHTheme.Spacing.md) {
                        ForEach(Array(viewModel.discoveredBarbers.enumerated()), id: \.element.id) { index, barber in
                            NavigationLink(value: barber) {
                                BarberRowView(barber: barber)
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, BHHTheme.Spacing.lg)
                            .staggeredAppear(index: index, isVisible: hasAppeared)
                        }
                    }
                } else {
                    VStack(spacing: BHHTheme.Spacing.md) {
                        Image(systemName: "person.2.slash")
                            .font(.largeTitle)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                        Text("Follow barbers to see activity here")
                            .font(BHHTheme.Typography.body)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, BHHTheme.Spacing.xxl)
                }
            } else {
                LazyVStack(spacing: BHHTheme.Spacing.md) {
                    ForEach(Array(viewModel.feedItems.enumerated()), id: \.element.id) { index, item in
                        NavigationLink(value: BarberNavID(id: item.barberId)) {
                            FeedRowCardView(item: item)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, BHHTheme.Spacing.lg)
                        .staggeredAppear(index: index, isVisible: hasAppeared)
                    }
                }
            }
        }
    }
}

// MARK: - Barbershop Card (Horizontal Carousel — matching reference)

struct BarberShopCard: View {
    let item: FeedRow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Large photo area
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md, style: .continuous)
                .fill(BHHTheme.Colors.backgroundSecondary)
                .frame(width: 280, height: 180)
                .overlay {
                    if let urlStr = item.avatarUrl, let url = URL(string: urlStr) {
                        AsyncImage(url: url) { image in
                            image
                                .resizable()
                                .scaledToFill()
                        } placeholder: {
                            Image(systemName: "scissors")
                                .font(.title)
                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                        }
                        .frame(width: 280, height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md, style: .continuous))
                    } else {
                        Image(systemName: "scissors")
                            .font(.largeTitle)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md, style: .continuous))

            // Info section
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                HStack(spacing: BHHTheme.Spacing.sm) {
                    // Small avatar/icon
                    AvatarView(
                        url: item.avatarUrl.flatMap { URL(string: $0) },
                        size: BHHTheme.AvatarSize.sm
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.barberName)
                            .font(BHHTheme.Typography.headline)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                            .lineLimit(1)

                        if let shopName = item.barberShopName {
                            Text(shopName)
                                .font(BHHTheme.Typography.caption)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }

                // "Rate now" CTA (matching reference's "Book now")
                Text("Rate now")
                    .font(BHHTheme.Typography.headline)
                    .foregroundStyle(BHHTheme.Colors.textOnDark)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, BHHTheme.Spacing.md)
                    .background(BHHTheme.Colors.ctaPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
            }
            .padding(BHHTheme.Spacing.md)
        }
        .frame(width: 280)
        .background(BHHTheme.Colors.backgroundPrimary)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
        )
    }
}

// MARK: - Discover Barber Card (for cold-start users)

struct DiscoverBarberCard: View {
    let barber: Barber

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md, style: .continuous)
                .fill(BHHTheme.Colors.backgroundSecondary)
                .frame(width: 280, height: 180)
                .overlay {
                    if let url = barber.photoURL {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Image(systemName: "scissors")
                                .font(.title)
                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                        }
                        .frame(width: 280, height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md, style: .continuous))
                    } else {
                        Image(systemName: "scissors")
                            .font(.largeTitle)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md, style: .continuous))

            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                HStack(spacing: BHHTheme.Spacing.sm) {
                    AvatarView(url: barber.photoURL, size: BHHTheme.AvatarSize.sm)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(barber.name)
                            .font(BHHTheme.Typography.headline)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                            .lineLimit(1)
                        if !barber.shopName.isEmpty {
                            Text(barber.shopName)
                                .font(BHHTheme.Typography.caption)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }

                Text("Rate now")
                    .font(BHHTheme.Typography.headline)
                    .foregroundStyle(BHHTheme.Colors.textOnDark)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, BHHTheme.Spacing.md)
                    .background(BHHTheme.Colors.ctaPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
            }
            .padding(BHHTheme.Spacing.md)
        }
        .frame(width: 280)
        .background(BHHTheme.Colors.backgroundPrimary)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
        )
    }
}

// MARK: - Recommended Barber Card

struct RecommendedBarberCard: View {
    let barber: RecommendedBarber

    var body: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
            HStack(spacing: BHHTheme.Spacing.sm) {
                AvatarView(
                    url: barber.barberPhotoUrl.flatMap { URL(string: $0) },
                    size: BHHTheme.AvatarSize.md
                )

                VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                    Text(barber.barberName)
                        .font(BHHTheme.Typography.headline)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                        .lineLimit(1)

                    if let shopName = barber.barberShopName {
                        Text(shopName)
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                ScoreBadge(score: barber.predictedScore)
            }

            Text("Based on \(barber.recommenderCount) similar user\(barber.recommenderCount == 1 ? "" : "s")")
                .font(BHHTheme.Typography.caption2)
                .foregroundStyle(BHHTheme.Colors.textTertiary)
        }
        .frame(width: 260)
        .padding(BHHTheme.Spacing.md)
        .background(BHHTheme.Colors.backgroundPrimary)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
        )
    }
}

// MARK: - Feed Row Card

struct FeedRowCardView: View {
    let item: FeedRow

    var body: some View {
        BHHCard {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                // User header
                HStack(spacing: BHHTheme.Spacing.sm) {
                    AvatarView(url: item.avatarUrl.flatMap { URL(string: $0) }, size: BHHTheme.AvatarSize.sm)

                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                        Text(item.displayName ?? item.username)
                            .font(BHHTheme.Typography.subheadline)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                        Text(item.ratedAt.timeAgoDisplay)
                            .font(BHHTheme.Typography.caption2)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                    }

                    Spacer()

                    ScoreBadge(score: item.score)
                }

                // Barber info
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                    Text(item.barberName)
                        .font(BHHTheme.Typography.headline)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                    if let shopName = item.barberShopName {
                        Text(shopName)
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)
                    }
                }

                // Review text
                if let review = item.review {
                    Text(review)
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                        .lineLimit(3)
                }

                // Tags
                if let tags = item.tags, !tags.isEmpty {
                    HStack(spacing: BHHTheme.Spacing.sm) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(BHHTheme.Typography.caption2)
                                .padding(.horizontal, BHHTheme.Spacing.sm)
                                .padding(.vertical, BHHTheme.Spacing.xs)
                                .background(BHHTheme.Colors.backgroundSecondary)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    NavigationStack {
        HomeView()
    }
}
