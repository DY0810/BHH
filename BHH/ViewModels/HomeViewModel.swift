import Foundation
import Observation

@MainActor @Observable
final class HomeViewModel {
    private(set) var feedItems: [FeedRow] = []
    private(set) var discoveredBarbers: [Barber] = []
    private(set) var nearestBarber: Barber?
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var locationDenied = false

    private let service = SupabaseService.shared
    private var locationTask: Task<Void, Never>?
    private var lastLoadTime: Date?

    func load(forceRefresh: Bool = false) async {
        // Staleness check — skip reload if data is fresh (< 60s)
        if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60, !feedItems.isEmpty || !discoveredBarbers.isEmpty {
            return
        }

        isLoading = true

        // Fetch feed immediately (no location dependency)
        if let userId = service.currentUser?.id {
            do {
                feedItems = try await service.fetchFeed(userId: userId)
            } catch {
                self.error = error.localizedDescription
            }
        }

        // Load discoverable barbers (independent of feed)
        do {
            let loc = await LocationService.shared.waitForLocation()
            if let loc = loc {
                do {
                    discoveredBarbers = try await service.discoverBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude
                    )
                } catch {
                    discoveredBarbers = try await service.fetchNearbyBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        radiusMiles: 25.0
                    )
                }
                // Fall back to all barbers if location-based search found nothing
                if discoveredBarbers.isEmpty {
                    discoveredBarbers = try await service.fetchAllBarbers()
                }
                locationDenied = false
            } else {
                locationDenied = LocationService.shared.authorizationStatus == .denied
                discoveredBarbers = try await service.fetchAllBarbers()
            }
        } catch {
            // Last resort fallback
            discoveredBarbers = (try? await service.fetchAllBarbers()) ?? []
        }

        if nearestBarber == nil {
            nearestBarber = discoveredBarbers.first
        }

        isLoading = false
        lastLoadTime = Date()

        observeLocationUpdates()
    }

    private func observeLocationUpdates() {
        locationTask?.cancel()
        guard nearestBarber == nil || locationDenied else { return }
        locationTask = Task {
            for await loc in LocationService.shared.locationUpdates() {
                // Location arrived late — discover real barbershops
                do {
                    let barbers = try await service.discoverBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude
                    )
                    discoveredBarbers = barbers
                    nearestBarber = barbers.first
                    locationDenied = false
                } catch {
                    let barbers = try? await service.fetchNearbyBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        radiusMiles: 10.0
                    )
                    if let barbers = barbers {
                        discoveredBarbers = barbers
                    }
                    nearestBarber = barbers?.first
                }
                if discoveredBarbers.isEmpty {
                    discoveredBarbers = (try? await service.fetchAllBarbers()) ?? []
                    nearestBarber = discoveredBarbers.first
                }
                break // Only need the first late update
            }
        }
    }
}
