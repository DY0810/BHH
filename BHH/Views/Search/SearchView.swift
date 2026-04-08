import SwiftUI

struct SearchView: View {
    @State private var viewModel = SearchViewModel()
    @State private var recViewModel = RecommendationViewModel()
    @State private var hasAppeared = false
    @State private var showFilters = false
    @State private var specialties: [String] = ["All", "Fades", "Lineups", "Beards", "Classic", "Textured"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xxl) {
                // Auto-discovery suggestion pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BHHTheme.Spacing.sm) {
                        DiscoveryPill(
                            icon: "location.fill",
                            label: "Near You",
                            isActive: viewModel.filters.maxDistance == 2
                        ) {
                            BHHHaptics.select()
                            if viewModel.filters.maxDistance == 2 {
                                viewModel.filters.maxDistance = nil
                            } else {
                                viewModel.filters.maxDistance = 2
                            }
                        }

                        DiscoveryPill(
                            icon: "star.fill",
                            label: "Highly Rated",
                            isActive: viewModel.filters.minRating == 8
                        ) {
                            BHHHaptics.select()
                            if viewModel.filters.minRating == 8 {
                                viewModel.filters.minRating = nil
                            } else {
                                viewModel.filters.minRating = 8
                            }
                        }

                        DiscoveryPill(
                            icon: "sparkles",
                            label: "New",
                            isActive: viewModel.filters.sortBy == .newest
                        ) {
                            BHHHaptics.select()
                            if viewModel.filters.sortBy == .newest {
                                viewModel.filters.sortBy = .distance
                            } else {
                                viewModel.filters.sortBy = .newest
                            }
                        }
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)
                }

                // Filter chips — outlined pills, black when selected
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BHHTheme.Spacing.sm) {
                        ForEach(specialties, id: \.self) { filter in
                            let isSelected = (filter == "All" && viewModel.selectedSpecialty == nil)
                                || viewModel.selectedSpecialty == filter
                            Button {
                                BHHHaptics.select()
                                viewModel.selectedSpecialty = filter == "All" ? nil : filter
                            } label: {
                                Text(filter)
                                    .pillChip(isSelected: isSelected)
                            }
                            .pressAnimation()
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)
                }

                // Recommended section
                if !recViewModel.recommendations.isEmpty {
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                        VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                            Text("Recommended")
                                .font(BHHTheme.Typography.title)
                                .foregroundStyle(BHHTheme.Colors.textPrimary)
                            Text("Suggested matches")
                                .font(BHHTheme.Typography.caption)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                        }
                        .padding(.horizontal, BHHTheme.Spacing.lg)

                        LazyVStack(spacing: BHHTheme.Spacing.sm) {
                            ForEach(recViewModel.recommendations) { rec in
                                BHHCard {
                                    HStack(spacing: BHHTheme.Spacing.md) {
                                        AvatarView(
                                            url: rec.barberPhotoUrl.flatMap { URL(string: $0) },
                                            size: BHHTheme.AvatarSize.md
                                        )

                                        VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                                            Text(rec.barberName)
                                                .font(BHHTheme.Typography.headline)
                                                .foregroundStyle(BHHTheme.Colors.textPrimary)

                                            if let shopName = rec.barberShopName {
                                                Text(shopName)
                                                    .font(BHHTheme.Typography.caption)
                                                    .foregroundStyle(BHHTheme.Colors.textSecondary)
                                            }

                                            Text("We think you'll rate this \(String(format: "%.1f", rec.predictedScore))")
                                                .font(BHHTheme.Typography.caption2)
                                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                                        }

                                        Spacer()

                                        ScoreBadge(score: rec.predictedScore)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, BHHTheme.Spacing.lg)
                            }
                        }
                    }
                }

                // Near You section
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                        Text("Near You")
                            .font(BHHTheme.Typography.title)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                        Text("Barbers around you")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)

                    if viewModel.isLoading && viewModel.filteredBarbers.isEmpty {
                        VStack(spacing: BHHTheme.Spacing.sm) {
                            ForEach(0..<4, id: \.self) { _ in
                                BarberRowSkeleton()
                            }
                        }
                        .padding(.horizontal, BHHTheme.Spacing.lg)
                    } else if viewModel.filteredBarbers.isEmpty && !viewModel.isLoading {
                        VStack(spacing: BHHTheme.Spacing.md) {
                            Image(systemName: "scissors")
                                .font(.largeTitle)
                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                            Text("No barbers found")
                                .font(BHHTheme.Typography.body)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, BHHTheme.Spacing.xxl)
                    } else {
                        LazyVStack(spacing: BHHTheme.Spacing.sm) {
                            ForEach(Array(viewModel.filteredBarbers.enumerated()), id: \.element.id) { index, barber in
                                NavigationLink(value: barber) {
                                    BarberRowView(barber: barber)
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, BHHTheme.Spacing.lg)
                                .staggeredAppear(index: index, isVisible: hasAppeared)
                            }
                        }
                    }
                }

                // Friends' favorites
                if !viewModel.filteredBarbers.isEmpty {
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                        VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                            Text("Friends' Favorites")
                                .font(BHHTheme.Typography.title)
                                .foregroundStyle(BHHTheme.Colors.textPrimary)
                            Text("Popular with your circle")
                                .font(BHHTheme.Typography.caption)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                        }
                        .padding(.horizontal, BHHTheme.Spacing.lg)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: BHHTheme.Spacing.md) {
                                ForEach(viewModel.filteredBarbers.prefix(3)) { barber in
                                    NavigationLink(value: barber) {
                                        BarberCardCompact(barber: barber)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, BHHTheme.Spacing.lg)
                        }
                    }
                }
            }
            .padding(.top, BHHTheme.Spacing.lg)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationTitle("Discover")
        .searchable(text: $viewModel.searchText, prompt: "Search barbers, shops, styles...")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    BHHHaptics.lightTap()
                    showFilters = true
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(
                            viewModel.filters.isDefault
                                ? BHHTheme.Colors.textPrimary
                                : BHHTheme.Colors.link
                        )
                        .overlay(alignment: .topTrailing) {
                            if !viewModel.filters.isDefault {
                                Text("\(viewModel.filters.activeCount)")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(BHHTheme.Colors.textOnDark)
                                    .frame(width: 16, height: 16)
                                    .background(BHHTheme.Colors.ctaPrimary)
                                    .clipShape(Circle())
                                    .offset(x: 6, y: -6)
                            }
                        }
                }
                .accessibilityLabel("Filters")
            }
        }
        .sheet(isPresented: $showFilters) {
            SearchFilterSheet(
                filters: $viewModel.filters,
                allSpecialties: specialties.filter { $0 != "All" }
            )
            .presentationDetents([.medium, .large])
        }
        .task {
            withAnimation(.spring(duration: 0.35).delay(0.1)) { hasAppeared = true }
            async let loadSearch: () = viewModel.load()
            async let loadRecs: () = recViewModel.load()
            _ = await (loadSearch, loadRecs)
            let allSpecs = Set(viewModel.barbers.flatMap(\.specialties))
            if !allSpecs.isEmpty {
                specialties = ["All"] + allSpecs.sorted()
            }
        }
    }
}

// MARK: - Discovery Pill

private struct DiscoveryPill: View {
    let icon: String
    let label: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: BHHTheme.Spacing.xs) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(label)
                    .font(BHHTheme.Typography.pillButton)
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)
            .padding(.vertical, BHHTheme.Spacing.sm + 2)
            .foregroundStyle(isActive ? BHHTheme.Colors.textOnDark : BHHTheme.Colors.textPrimary)
            .background(isActive ? BHHTheme.Colors.ctaPrimary : .clear)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(isActive ? .clear : BHHTheme.Colors.border, lineWidth: 1)
            )
        }
        .pressAnimation()
    }
}

// MARK: - Barber Row

struct BarberRowView: View {
    let barber: Barber
    var score: Double?

    var body: some View {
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

                    HStack(spacing: BHHTheme.Spacing.xs) {
                        ForEach(barber.specialties.prefix(2), id: \.self) { spec in
                            Text(spec)
                                .font(BHHTheme.Typography.caption2)
                                .padding(.horizontal, BHHTheme.Spacing.sm)
                                .padding(.vertical, BHHTheme.Spacing.xs)
                                .background(BHHTheme.Colors.backgroundSecondary)
                                .clipShape(Capsule())
                        }

                        if let dist = barber.distanceMiles {
                            Text(String(format: "%.1f mi", dist))
                                .font(BHHTheme.Typography.caption2)
                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                        }
                    }
                }

                Spacer()

                if let score {
                    ScoreBadge(score: score)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Compact Barber Card (Horizontal scroll)

struct BarberCardCompact: View {
    let barber: Barber
    var score: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
            // Photo
            RoundedRectangle(cornerRadius: BHHTheme.Radius.sm)
                .fill(BHHTheme.Colors.backgroundSecondary)
                .frame(width: 160, height: 120)
                .overlay {
                    if let photoURL = barber.photoURL {
                        AsyncImage(url: photoURL) { image in
                            image
                                .resizable()
                                .scaledToFill()
                        } placeholder: {
                            Image(systemName: "scissors")
                                .font(.title)
                                .foregroundStyle(BHHTheme.Colors.textTertiary)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
                    } else {
                        Image(systemName: "scissors")
                            .font(.title)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                    }
                }

            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                HStack {
                    Text(barber.name)
                        .font(BHHTheme.Typography.subheadline)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                    Spacer()
                    if let score {
                        ScoreBadge(score: score)
                    }
                }

                Text(barber.shopName)
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
        }
        .frame(width: 160)
        .padding(BHHTheme.Spacing.sm)
        .background(BHHTheme.Colors.backgroundPrimary)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
        )
    }
}

#Preview {
    NavigationStack {
        SearchView()
    }
}
