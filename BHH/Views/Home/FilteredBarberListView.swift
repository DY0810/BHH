import SwiftUI

struct FilteredBarberListView: View {
    let filter: BarberListFilter

    @State private var barbers: [Barber] = []
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var hasAppeared = false
    @State private var hasMore = true
    @State private var offset = 0
    @State private var toast: BHHToast?

    private let service = SupabaseService.shared
    private let pageSize = 20

    var body: some View {
        ScrollView {
            if isLoading && barbers.isEmpty {
                VStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(0..<5, id: \.self) { _ in
                        BarberRowSkeleton()
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
                .padding(.top, BHHTheme.Spacing.md)
            } else if barbers.isEmpty && !isLoading {
                VStack(spacing: BHHTheme.Spacing.md) {
                    Image(systemName: emptyStateIcon)
                        .font(.largeTitle)
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                    Text(emptyStateMessage)
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)

                    BHHButton(title: "Retry", style: .secondary) {
                        Task { await loadBarbers() }
                    }
                    .frame(width: 120)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, BHHTheme.Spacing.xxl)
            } else {
                LazyVStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(Array(barbers.enumerated()), id: \.element.id) { index, barber in
                        NavigationLink(value: barber) {
                            BarberRowView(barber: barber)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, BHHTheme.Spacing.lg)
                        .staggeredAppear(index: index, isVisible: hasAppeared)
                        .onAppear {
                            if index == barbers.count - 3 && hasMore && !isLoadingMore {
                                Task { await loadMore() }
                            }
                        }
                    }

                    if isLoadingMore {
                        ProgressView()
                            .tint(BHHTheme.Colors.textPrimary)
                            .padding(.vertical, BHHTheme.Spacing.lg)
                    }
                }
                .padding(.top, BHHTheme.Spacing.lg)
            }
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationTitle(filter.title)
        .task {
            await loadBarbers()
            withAnimation { hasAppeared = true }
        }
        .bhhToast(item: $toast)
    }

    private var emptyStateIcon: String {
        switch filter {
        case .nearby, .trending: "location.slash"
        case .topRated, .newest: "scissors"
        }
    }

    private var emptyStateMessage: String {
        switch filter {
        case .nearby, .trending: "No barbers found near you.\nTry expanding your search area."
        case .topRated: "No rated barbers yet."
        case .newest: "No barbers found."
        }
    }

    private func loadBarbers() async {
        isLoading = true
        offset = 0
        hasMore = true
        defer { isLoading = false }

        do {
            switch filter {
            case .nearby:
                let loc = await LocationService.shared.waitForLocation()
                if let loc {
                    // Discover real barbershops via Google Places, fall back to Supabase
                    do {
                        barbers = try await service.discoverBarbers(
                            latitude: loc.coordinate.latitude,
                            longitude: loc.coordinate.longitude
                        )
                    } catch {
                        barbers = try await service.fetchNearbyBarbers(
                            latitude: loc.coordinate.latitude,
                            longitude: loc.coordinate.longitude,
                            radiusMiles: 25.0
                        )
                    }
                }
                // Fall back to all barbers if location-based search found nothing (or no location)
                if barbers.isEmpty {
                    barbers = try await service.fetchAllBarbers()
                }
                hasMore = false // nearby returns all at once

            case .topRated:
                barbers = try await service.fetchTopRatedBarbers(limit: pageSize, offset: 0)
                offset = barbers.count
                hasMore = barbers.count >= pageSize

            case .newest:
                barbers = try await service.fetchAllBarbers(orderBy: "created_at.desc")
                hasMore = false

            case .trending:
                let loc = await LocationService.shared.waitForLocation()
                if let loc {
                    do {
                        barbers = try await service.discoverBarbers(
                            latitude: loc.coordinate.latitude,
                            longitude: loc.coordinate.longitude
                        )
                    } catch {
                        barbers = try await service.fetchNearbyBarbers(
                            latitude: loc.coordinate.latitude,
                            longitude: loc.coordinate.longitude,
                            radiusMiles: 25.0
                        )
                    }
                }
                // Fall back to all barbers if location-based search found nothing (or no location)
                if barbers.isEmpty {
                    barbers = try await service.fetchAllBarbers()
                }
                hasMore = false
            }
        } catch {
            toast = BHHToast(text: "Couldn't load barbers. Please try again.", style: .error)
        }
    }

    private func loadMore() async {
        guard hasMore, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }

        do {
            switch filter {
            case .topRated:
                let more = try await service.fetchTopRatedBarbers(limit: pageSize, offset: offset)
                barbers.append(contentsOf: more)
                offset += more.count
                hasMore = more.count >= pageSize
            default:
                hasMore = false
            }
        } catch {
            // Silent — pagination failure is non-critical
        }
    }
}
