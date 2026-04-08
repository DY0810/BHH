import Foundation
import Observation

// MARK: - Search Filters

enum SortOption: String, CaseIterable {
    case distance = "Distance"
    case rating = "Rating"
    case newest = "Newest"
}

struct SearchFilters {
    var maxDistance: Double? = nil   // miles, nil = any
    var minRating: Double? = nil    // 0-10, nil = any
    var specialties: Set<String> = []
    var sortBy: SortOption = .distance

    var activeCount: Int {
        var count = 0
        if maxDistance != nil { count += 1 }
        if minRating != nil { count += 1 }
        if !specialties.isEmpty { count += 1 }
        if sortBy != .distance { count += 1 }
        return count
    }

    var isDefault: Bool { activeCount == 0 }
}

// MARK: - Search View Model

@MainActor @Observable
final class SearchViewModel {
    private(set) var barbers: [Barber] = []
    private(set) var filteredBarbers: [Barber] = []
    private(set) var searchResults: [Barber]?
    private(set) var isLoading = false
    private(set) var isSearching = false
    private(set) var error: String?
    private(set) var locationDenied = false

    var searchText = "" {
        didSet {
            filterBarbers()
            debounceServerSearch()
        }
    }

    var selectedSpecialty: String? {
        didSet { filterBarbers() }
    }

    var filters = SearchFilters() {
        didSet { filterBarbers() }
    }

    private let service = SupabaseService.shared
    private var locationTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var userLocation: (lat: Double, lng: Double)?
    private var lastLoadTime: Date?

    /// Convert user's maxDistance filter (miles) to meters for the edge function.
    /// Falls back to 16 km (~10 miles) when no filter is set.
    private var radiusMeters: Int {
        if let miles = filters.maxDistance {
            return Int(miles * 1609.34)
        }
        return 16000
    }

    func load(forceRefresh: Bool = false) async {
        if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60, !barbers.isEmpty {
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let loc = await LocationService.shared.waitForLocation()
            if let loc = loc {
                userLocation = (loc.coordinate.latitude, loc.coordinate.longitude)
                // Discover real barbershops via Google Places, fall back to Supabase
                do {
                    barbers = try await service.discoverBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        radiusMeters: radiusMeters
                    )
                } catch {
                    barbers = try await service.fetchNearbyBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        radiusMiles: 25.0
                    )
                }
                // Fall back to all barbers if location-based search found nothing
                if barbers.isEmpty {
                    barbers = try await service.fetchAllBarbers()
                }
                locationDenied = false
            } else {
                locationDenied = LocationService.shared.authorizationStatus == .denied
                barbers = try await service.fetchAllBarbers()
            }
            filterBarbers()
        } catch {
            self.error = error.localizedDescription
        }

        lastLoadTime = Date()
        observeLocationUpdates()
    }

    func resetFilters() {
        filters = SearchFilters()
        selectedSpecialty = nil
    }

    /// Client-side instant filter (specialties + text preview + advanced filters)
    private func filterBarbers() {
        // If server search returned results, use those as base
        var result = searchResults ?? barbers

        // Text search
        if searchResults == nil && !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter {
                $0.name.lowercased().contains(query) ||
                $0.shopName.lowercased().contains(query) ||
                $0.specialties.contains { $0.lowercased().contains(query) }
            }
        }

        // Quick-filter chip (single specialty from the horizontal scroll)
        if let specialty = selectedSpecialty, specialty != "All" {
            result = result.filter {
                $0.specialties.contains { $0.lowercased().contains(specialty.lowercased()) }
            }
        }

        // Advanced filter: max distance
        if let maxDist = filters.maxDistance {
            result = result.filter { barber in
                guard let dist = barber.distanceMiles else { return false }
                return dist <= maxDist
            }
        }

        // Advanced filter: min rating
        if let minRat = filters.minRating {
            result = result.filter { barber in
                guard let score = barber.avgScore else { return false }
                return score >= minRat
            }
        }

        // Advanced filter: specialties multi-select
        if !filters.specialties.isEmpty {
            let lowerFilters = filters.specialties.map { $0.lowercased() }
            result = result.filter { barber in
                barber.specialties.contains { spec in
                    lowerFilters.contains { spec.lowercased().contains($0) }
                }
            }
        }

        // Sort
        switch filters.sortBy {
        case .distance:
            result.sort { ($0.distanceMiles ?? .infinity) < ($1.distanceMiles ?? .infinity) }
        case .rating:
            result.sort { ($0.avgScore ?? 0) > ($1.avgScore ?? 0) }
        case .newest:
            result.sort { $0.createdAt > $1.createdAt }
        }

        filteredBarbers = result
    }

    /// Debounced server-side search (300ms)
    private func debounceServerSearch() {
        searchTask?.cancel()

        guard searchText.count >= 2 else {
            searchResults = nil
            filterBarbers()
            return
        }

        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }

            isSearching = true
            defer { isSearching = false }

            do {
                let results = try await service.searchBarbers(
                    query: searchText,
                    latitude: userLocation?.lat,
                    longitude: userLocation?.lng
                )
                guard !Task.isCancelled else { return }
                searchResults = results
                filterBarbers()
            } catch {
                // Fall back to client-side filtering (already applied)
            }
        }
    }

    private func observeLocationUpdates() {
        locationTask?.cancel()
        guard locationDenied || barbers.isEmpty else { return }
        locationTask = Task {
            for await loc in LocationService.shared.locationUpdates() {
                userLocation = (loc.coordinate.latitude, loc.coordinate.longitude)
                do {
                    barbers = try await service.discoverBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        radiusMeters: radiusMeters
                    )
                    locationDenied = false
                    filterBarbers()
                } catch {
                    barbers = (try? await service.fetchNearbyBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        radiusMiles: 25.0
                    )) ?? []
                }
                if barbers.isEmpty {
                    barbers = (try? await service.fetchAllBarbers()) ?? []
                }
                filterBarbers()
                break
            }
        }
    }
}
