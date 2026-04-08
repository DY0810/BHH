# Plan: Wire Real Location Data Throughout BHH App

**Created:** 2026-04-03
**Goal:** Replace all "fake" data displays with location-aware, real data from Supabase using the existing `nearby_barbers` PostGIS RPC function, and fix the location system so it actually works.

---

## Problem Analysis

The backend is solid — PostGIS is enabled, `nearby_barbers(lat, lng, radius_miles)` RPC exists, and all barber data has real NYC coordinates. But the iOS app **never uses location-based queries**:

1. **Every ViewModel calls `fetchAllBarbers()`** — returns all 28 barbers alphabetically, ignoring user location
2. **HomeViewModel** sets `nearestBarber = barbers.first` (alphabetical first, not geographically nearest)
3. **SearchView** says "Trending Near You" but shows all barbers with no proximity sorting
4. **MapViewModel** loads all barbers and fits camera to them instead of centering on user + showing nearby
5. **FilteredBarberListView** `.nearby` and `.topRated` filters are stubs (TODO comments, no implementation)
6. **LocationService** exists and works but is only instantiated in MapViewModel — not shared app-wide
7. **Feed** is correctly wired to `user_feed` RPC but shows empty because user follows nobody (not a location issue)

### Existing Backend APIs (verified in Supabase)

| RPC Function | Parameters | Returns | Status |
|---|---|---|---|
| `nearby_barbers` | `lat`, `lng`, `radius_miles` | barbers + `distance_miles` | **EXISTS, UNUSED by app** |
| `user_feed` | `p_user_id`, `p_limit`, `p_offset` | feed rows from followed users | Used correctly |
| `user_rankings` | `p_user_id` | ranked barbers by score | Used correctly |
| `recommended_barbers` | `p_user_id`, `p_limit` | collaborative filtering results | Used correctly |
| `barber_stats` | `p_barber_id`, `p_user_id` | ratings stats for a barber | Used correctly |

### Key Constraint
All 28 barbers are in NYC. The user needs to be in NYC (or simulator set to NYC) to see results. The app should handle "no nearby barbers" gracefully with a fallback to all barbers.

---

## Phase 1: Make LocationService a Shared Singleton

**What:** Convert `LocationService` from per-ViewModel instance to a shared app-wide singleton so all ViewModels can access user location.

### Files to modify:
- `BHH/Services/LocationService.swift` — Add `static let shared` singleton, add a `waitForLocation()` async method that waits up to ~3 seconds for first fix
- `BHH/App/BHHApp.swift` — Start location services on app launch after auth

### Implementation details:

**LocationService.swift changes:**
```swift
// Add to LocationService class:
static let shared = LocationService()

/// Waits up to `timeout` seconds for a location fix. Returns nil if timeout.
func waitForLocation(timeout: TimeInterval = 3.0) async -> CLLocation? {
    if let loc = currentLocation { return loc }
    requestPermission()
    let deadline = Date().addingTimeInterval(timeout)
    while currentLocation == nil && Date() < deadline {
        try? await Task.sleep(for: .milliseconds(100))
    }
    return currentLocation
}
```

**BHHApp.swift changes:**
- After successful auth/session restore, call `LocationService.shared.requestPermission()` and `LocationService.shared.startUpdating()`

### Verification:
- `LocationService.shared` is accessible from any ViewModel
- Location updates begin immediately after auth
- `waitForLocation()` returns within 3s even if permission denied

### Anti-patterns to avoid:
- Don't block app startup on location
- Don't create multiple CLLocationManager instances (causes conflicts)

---

## Phase 2: Wire Nearby Barbers into HomeViewModel

**What:** Replace `fetchAllBarbers()` with `fetchNearbyBarbers()` in HomeViewModel. Show the actual nearest barber, sorted by distance.

### Files to modify:
- `BHH/ViewModels/HomeViewModel.swift`

### Implementation:
```swift
// In HomeViewModel.load():
// 1. Get user location (with timeout)
// 2. If location available, use fetchNearbyBarbers()
// 3. If no location, fall back to fetchAllBarbers()
// 4. Set nearestBarber to the first result (which IS the nearest when using nearby_barbers)

let location = LocationService.shared
let loc = await location.waitForLocation(timeout: 3.0)

if let loc = loc {
    let barbers = try await service.fetchNearbyBarbers(
        latitude: loc.coordinate.latitude,
        longitude: loc.coordinate.longitude,
        radiusMiles: 10.0
    )
    nearestBarber = barbers.first
} else {
    // Fallback: show all barbers, pick first alphabetically
    let barbers = try await service.fetchAllBarbers()
    nearestBarber = barbers.first
}
```

### Add `distance_miles` to Barber model:
The `nearby_barbers` RPC returns an extra `distance_miles` field. Add it as an optional property to the Barber model so it can be displayed.

**BHH/Models/Barber.swift:**
```swift
// Add optional field:
let distanceMiles: Double?

// In CodingKeys:
case distanceMiles = "distance_miles"

// In init(from decoder:):
distanceMiles = try c.decodeIfPresent(Double.self, forKey: .distanceMiles)

// In memberwise init, add parameter with default nil
```

### Verification:
- Home screen shows the geographically nearest barber (not alphabetically first)
- If no location, gracefully falls back to all barbers
- No crash if location permission denied

---

## Phase 3: Wire Nearby Barbers into SearchViewModel

**What:** Make SearchView show barbers sorted by distance. The "Trending Near You" section should actually be near the user.

### Files to modify:
- `BHH/ViewModels/SearchViewModel.swift`

### Implementation:
```swift
// In SearchViewModel.load():
let loc = await LocationService.shared.waitForLocation(timeout: 3.0)
if let loc = loc {
    barbers = try await service.fetchNearbyBarbers(
        latitude: loc.coordinate.latitude,
        longitude: loc.coordinate.longitude,
        radiusMiles: 25.0  // wider radius for search/discovery
    )
} else {
    barbers = try await service.fetchAllBarbers()
}
filterBarbers()
```

### Verification:
- Search results ordered by proximity when location available
- Filter chips still work on the location-sorted list
- Fallback to all barbers if no location

---

## Phase 4: Fix MapViewModel to Use Location + Nearby Barbers

**What:** Center map on user location and load nearby barbers instead of all barbers.

### Files to modify:
- `BHH/ViewModels/MapViewModel.swift`

### Implementation:
```swift
// Replace the private LocationService instance with the shared one
// Remove: private let location = LocationService()
// Use: LocationService.shared

func loadBarbers() async {
    isLoading = true
    defer { isLoading = false }
    
    let location = LocationService.shared
    let loc = await location.waitForLocation(timeout: 3.0)
    
    do {
        if let loc = loc {
            // Center on user first
            cameraPosition = .region(MKCoordinateRegion(
                center: loc.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
            ))
            barbers = try await service.fetchNearbyBarbers(
                latitude: loc.coordinate.latitude,
                longitude: loc.coordinate.longitude,
                radiusMiles: 10.0
            )
        } else {
            // No location — load all and fit camera
            barbers = try await service.fetchAllBarbers()
            fitCameraToBarbers()
        }
    } catch {
        self.error = error.localizedDescription
    }
}

func distanceTo(_ barber: Barber) -> Double? {
    // Prefer pre-computed distance from RPC if available
    if let d = barber.distanceMiles { return d }
    guard let loc = LocationService.shared.currentLocation else { return nil }
    let barberLoc = CLLocation(latitude: barber.latitude, longitude: barber.longitude)
    return loc.distance(from: barberLoc) / 1609.34
}
```

### Verification:
- Map centers on user location (not fitted to all barbers)
- Only nearby barbers shown as pins
- Distance shown on barber card is accurate
- Works on simulator with custom location set to NYC

---

## Phase 5: Implement FilteredBarberListView Filters

**What:** Make the quick-action filters (Top Rated, Nearby, Newest, Trending) actually work with real data.

### Files to modify:
- `BHH/Views/Home/FilteredBarberListView.swift`

### Implementation:
```swift
private func loadBarbers() async {
    isLoading = true
    defer { isLoading = false }
    
    do {
        switch filter {
        case .nearby:
            let loc = await LocationService.shared.waitForLocation(timeout: 3.0)
            if let loc = loc {
                barbers = try await service.fetchNearbyBarbers(
                    latitude: loc.coordinate.latitude,
                    longitude: loc.coordinate.longitude,
                    radiusMiles: 25.0
                )
            } else {
                barbers = try await service.fetchAllBarbers()
            }
            
        case .topRated:
            // Load all barbers, fetch stats, sort by avg score
            var allBarbers = try await service.fetchAllBarbers()
            // For now, just show all — proper sorting would need batch stats
            barbers = allBarbers
            
        case .newest:
            var allBarbers = try await service.fetchAllBarbers()
            allBarbers.sort { $0.createdAt > $1.createdAt }
            barbers = allBarbers
            
        case .trending:
            // Same as nearby for now — trending needs rating velocity data
            let loc = await LocationService.shared.waitForLocation(timeout: 3.0)
            if let loc = loc {
                barbers = try await service.fetchNearbyBarbers(
                    latitude: loc.coordinate.latitude,
                    longitude: loc.coordinate.longitude,
                    radiusMiles: 25.0
                )
            } else {
                barbers = try await service.fetchAllBarbers()
            }
        }
    } catch {
        // Silently fail
    }
}
```

### Also show distance in BarberRowView:
- If `barber.distanceMiles` is set, show it (e.g. "0.3 mi away")

### Verification:
- "Nearby" filter shows barbers sorted by distance
- "Newest" filter sorts by creation date
- Distance labels appear when available

---

## Phase 6: Display Distance Throughout the App

**What:** Show distance badges/labels wherever barbers are listed.

### Files to modify:
- `BHH/Views/Search/SearchView.swift` (BarberRowView) — show distance if available
- `BHH/Views/Home/HomeView.swift` (nearest barber card) — show distance

### Implementation for BarberRowView:
```swift
// In BarberRowView, after specialties:
if let dist = barber.distanceMiles {
    Text(String(format: "%.1f mi", dist))
        .font(BHHTheme.Typography.caption2)
        .foregroundStyle(BHHTheme.Colors.textTertiary)
}
```

### Implementation for nearestBarberCard:
```swift
// Show distance to nearest barber
if let barber = viewModel.nearestBarber, let dist = barber.distanceMiles {
    Text(String(format: "%.1f mi away", dist))
        .font(BHHTheme.Typography.caption)
        .foregroundStyle(.black.opacity(0.7))
}
```

### Verification:
- Distance shown next to barbers in search results
- Distance shown on nearest barber card on home screen
- No distance shown when location unavailable (graceful)

---

## Phase 7: Build Verification

### Checklist:
- [ ] `xcodebuild build` succeeds with no errors
- [ ] LocationService.shared is used everywhere (no duplicate CLLocationManager instances)
- [ ] `fetchNearbyBarbers()` called in Home, Search, Map, and FilteredBarberList
- [ ] `fetchAllBarbers()` only used as fallback when no location
- [ ] `distanceMiles` optional on Barber model doesn't break existing decoders
- [ ] Simulator with NYC location shows nearby barbers sorted by distance
- [ ] Simulator with no location falls back gracefully to all barbers
- [ ] No hardcoded sample data displayed in any live view (samples only in #Preview)

---

## Summary of Changes by File

| File | Change |
|---|---|
| `LocationService.swift` | Add `shared` singleton, `waitForLocation()` |
| `Barber.swift` | Add optional `distanceMiles` field |
| `HomeViewModel.swift` | Use `fetchNearbyBarbers()` with fallback |
| `SearchViewModel.swift` | Use `fetchNearbyBarbers()` with fallback |
| `MapViewModel.swift` | Use shared LocationService, center on user, fetch nearby |
| `FilteredBarberListView.swift` | Implement `.nearby` and `.trending` filters with location |
| `SearchView.swift` (BarberRowView) | Show distance label |
| `HomeView.swift` | Show distance on nearest barber card |
| `BHHApp.swift` | Start location services after auth |
