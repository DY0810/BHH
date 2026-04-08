import CoreLocation
import Observation

@MainActor @Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    private let manager = CLLocationManager()

    private(set) var currentLocation: CLLocation?
    private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined

    /// Continuations for locationUpdates() subscribers — delegate pushes to all of them
    private var locationContinuations: [UUID: AsyncStream<CLLocation>.Continuation] = [:]

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        authorizationStatus = manager.authorizationStatus
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    func startUpdating() {
        guard isAuthorized else {
            requestPermission()
            return
        }
        manager.startUpdatingLocation()
    }

    func stopUpdating() {
        manager.stopUpdatingLocation()
    }

    /// Waits up to `timeout` seconds for a location fix. Returns nil if unavailable.
    func waitForLocation(timeout: TimeInterval = 5.0) async -> CLLocation? {
        if let loc = currentLocation { return loc }
        requestPermission()

        return await withCheckedContinuation { continuation in
            var resumed = false
            let resumeOnce: (CLLocation?) -> Void = { loc in
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: loc)
            }

            // Fallback check loop — polls at 250ms, resolves via continuation
            let task = Task { @MainActor in
                while !Task.isCancelled {
                    if let loc = currentLocation {
                        resumeOnce(loc)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }

            // Timeout
            Task {
                try? await Task.sleep(for: .seconds(timeout))
                resumeOnce(currentLocation)
                task.cancel()
            }
        }
    }

    /// Event-driven stream that emits whenever the CLLocationManager delegate fires.
    /// No polling — yields are pushed from didUpdateLocations.
    func locationUpdates() -> AsyncStream<CLLocation> {
        let id = UUID()
        return AsyncStream { continuation in
            self.locationContinuations[id] = continuation
            // Immediately yield current location if available
            if let loc = currentLocation {
                continuation.yield(loc)
            }
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor in
                    self?.locationContinuations.removeValue(forKey: id)
                }
            }
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            currentLocation = locations.last
            if let loc = currentLocation {
                for (_, cont) in locationContinuations {
                    cont.yield(loc)
                }
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            authorizationStatus = status
            if isAuthorized {
                self.manager.startUpdatingLocation()
            }
        }
    }
}
