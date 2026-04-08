import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: 0) {
                NavigationStack {
                    HomeView()
                        .barberNavigationDestination()
                }
            }

            Tab("Search", systemImage: "magnifyingglass", value: 1) {
                NavigationStack {
                    SearchView()
                        .barberNavigationDestination()
                }
            }

            Tab("Map", systemImage: "map.fill", value: 2) {
                NavigationStack {
                    MapTabView()
                        .barberNavigationDestination()
                }
            }

            Tab("Rate", systemImage: "star.fill", value: 3) {
                NavigationStack {
                    RateTabView()
                        .barberNavigationDestination()
                }
            }

            Tab("Profile", systemImage: "person.fill", value: 4) {
                NavigationStack {
                    ProfileView()
                        .barberNavigationDestination()
                }
            }
        }
        .tint(BHHTheme.Colors.textPrimary)
    }
}

// MARK: - Shared Navigation Destination

extension View {
    func barberNavigationDestination() -> some View {
        self
            .navigationDestination(for: Barber.self) { barber in
                BarberDetailView(barber: barber)
            }
            .navigationDestination(for: BarberNavID.self) { nav in
                BarberDetailLoadingView(barberId: nav.id)
            }
    }
}

/// Fetches a barber by ID then shows the detail view
struct BarberDetailLoadingView: View {
    let barberId: String
    @State private var barber: Barber?
    @State private var error: String?

    var body: some View {
        Group {
            if let barber {
                BarberDetailView(barber: barber)
            } else if let error {
                VStack(spacing: BHHTheme.Spacing.md) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                    Text(error)
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }
            } else {
                ProgressView()
                    .tint(BHHTheme.Colors.textPrimary)
            }
        }
        .task(id: barberId) {
            barber = nil
            error = nil
            do {
                barber = try await SupabaseService.shared.fetchBarber(id: barberId)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

#Preview {
    ContentView()
}
