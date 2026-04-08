import Foundation
import MapKit
import Observation
import SwiftUI

@MainActor @Observable
final class MapViewModel {
    private(set) var barbers: [Barber] = []
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var locationDenied = false

    var selectedBarber: Barber?
    var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)

    private let service = SupabaseService.shared
    private var locationTask: Task<Void, Never>?
    private var lastLoadTime: Date?

    func loadBarbers(forceRefresh: Bool = false) async {
        if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60, !barbers.isEmpty {
            return
        }

        isLoading = true
        defer { isLoading = false }

        let loc = await LocationService.shared.waitForLocation()

        do {
            if let loc = loc {
                cameraPosition = .region(MKCoordinateRegion(
                    center: loc.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
                ))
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
                        radiusMiles: 10.0
                    )
                }
                // Fall back to all barbers if location-based search found nothing
                if barbers.isEmpty {
                    barbers = try await service.fetchAllBarbers()
                    fitCameraToBarbers()
                }
                locationDenied = false
            } else {
                locationDenied = LocationService.shared.authorizationStatus == .denied
                barbers = try await service.fetchAllBarbers()
                fitCameraToBarbers()
            }
        } catch {
            self.error = error.localizedDescription
        }

        lastLoadTime = Date()

        // Watch for late location arrival
        observeLocationUpdates()
    }

    private func fitCameraToBarbers() {
        guard !barbers.isEmpty else { return }
        let lats = barbers.map(\.latitude)
        let lngs = barbers.map(\.longitude)
        let center = CLLocationCoordinate2D(
            latitude: (lats.min()! + lats.max()!) / 2,
            longitude: (lngs.min()! + lngs.max()!) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max((lats.max()! - lats.min()!) * 1.4, 0.02),
            longitudeDelta: max((lngs.max()! - lngs.min()!) * 1.4, 0.02)
        )
        cameraPosition = .region(MKCoordinateRegion(center: center, span: span))
    }

    /// Distance in miles from current location to a barber
    func distanceTo(_ barber: Barber) -> Double? {
        if let d = barber.distanceMiles { return d }
        guard let loc = LocationService.shared.currentLocation else { return nil }
        let barberLoc = CLLocation(latitude: barber.latitude, longitude: barber.longitude)
        return loc.distance(from: barberLoc) / 1609.34
    }

    private func observeLocationUpdates() {
        locationTask?.cancel()
        guard locationDenied || barbers.isEmpty else { return }
        locationTask = Task {
            for await loc in LocationService.shared.locationUpdates() {
                cameraPosition = .region(MKCoordinateRegion(
                    center: loc.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
                ))
                do {
                    barbers = try await service.discoverBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude
                    )
                    locationDenied = false
                } catch {
                    barbers = (try? await service.fetchNearbyBarbers(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        radiusMiles: 10.0
                    )) ?? []
                }
                if barbers.isEmpty {
                    barbers = (try? await service.fetchAllBarbers()) ?? []
                    fitCameraToBarbers()
                }
                break
            }
        }
    }
}
