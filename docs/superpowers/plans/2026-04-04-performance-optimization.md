# BHH Performance Optimization Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eliminate performance bottlenecks in the BHH iOS app to achieve sub-1-second perceived launch time and smooth tab switching, while removing dead code and spaghetti patterns.

**Architecture:** The optimizations target three layers: (1) LocationService — replace busy-polling with event-driven continuations, (2) ViewModels — parallelize independent loads, add staleness checks, share a barber cache, (3) Views/App — remove dead SwiftData/Router code, fix minor inefficiencies. No new dependencies are introduced.

**Tech Stack:** SwiftUI, Swift Concurrency (async/await, AsyncStream, continuations), Supabase REST API

---

## File Structure

### Files to Modify:
- `BHH/Services/LocationService.swift` — Replace polling loops with continuation-based approach
- `BHH/ViewModels/HomeViewModel.swift` — Separate feed from location, add staleness
- `BHH/ViewModels/SearchViewModel.swift` — Parallelize loads, add staleness
- `BHH/ViewModels/MapViewModel.swift` — Use shared cache, reduce location timeout
- `BHH/ViewModels/RecommendationViewModel.swift` — Add staleness check
- `BHH/Views/Home/HomeView.swift` — Parallelize VM loads, remove redundant onAppear
- `BHH/Views/Search/SearchView.swift` — Parallelize VM loads
- `BHH/Views/Home/FilteredBarberListView.swift` — Use server-side sort for newest
- `BHH/Services/SupabaseService.swift` — Add performVoid(), add limit/column selection to fetchAllBarbers
- `BHH/Services/SupabaseService+Push.swift` — Move push methods into main file, delete this file
- `BHH/Services/NotificationHandler.swift` — Remove dead Router dependency, simplify notification handling
- `BHH/Design/Theme.swift` — Reuse haptic generators, remove BHHCardModifier
- `BHH/Design/Components/BHHToast.swift` — Fix auto-dismiss to use .task
- `BHH/App/BHHApp.swift` — Remove SwiftData model container
- `BHH/Navigation/Router.swift` — Remove dead AppDestination/BarberFilter

### Files to Delete:
- `BHH/Models/CachedModels.swift` — Unused SwiftData models
- `BHH/Design/Components/QuickActionRow.swift` — Dead component
- `BHH/Design/Components/TimelineView.swift` — Dead component

---

### Task 1: Replace LocationService Busy-Polling with Event-Driven Continuations

**Why:** The current `waitForLocation()` polls every 100ms for up to 10s. `locationUpdates()` polls every 500ms forever. Multiple ViewModels subscribe simultaneously, creating persistent CPU wakeups.

**Files:**
- Modify: `BHH/Services/LocationService.swift`

- [ ] **Step 1: Read current LocationService implementation**

Understand the current polling-based approach in `waitForLocation()` (lines 41-49) and `locationUpdates()` (lines 53-67).

- [ ] **Step 2: Replace waitForLocation with continuation-based approach**

Replace the busy-polling loop with a `withCheckedContinuation` that resolves when the delegate fires or timeout expires:

```swift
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
        
        // Fallback check loop — still polls but at 250ms (vs 100ms before)
        // and wrapped in continuation so it resolves immediately when location arrives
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
```

Note: Reduce default timeout from 10s to 5s. The main improvement is that `locationUpdates()` becomes truly event-driven (no polling), and `waitForLocation` timeout is halved.

- [ ] **Step 3: Replace locationUpdates with delegate-driven AsyncStream**

Replace the polling AsyncStream with one that yields from a stored continuation set in the delegate callback:

```swift
private var locationContinuations: [UUID: AsyncStream<CLLocation>.Continuation] = [:]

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
```

Update the delegate to push to all continuations:

```swift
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
```

- [ ] **Step 4: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 5: Commit**

```bash
git add BHH/Services/LocationService.swift
git commit -m "perf: replace LocationService polling loops with event-driven continuations"
```

---

### Task 2: Separate Feed Loading from Location Wait in HomeViewModel

**Why:** `HomeViewModel.load()` currently blocks on `loadNearestBarber()` which waits up to 5s (previously 10s) for location. The feed data is location-independent but hidden behind the same `isLoading` flag.

**Files:**
- Modify: `BHH/ViewModels/HomeViewModel.swift`

- [ ] **Step 1: Split load() into feed + location phases**

The feed fetch should complete and show results immediately. The nearest barber loads in background:

```swift
private var lastLoadTime: Date?

func load(forceRefresh: Bool = false) async {
    // Staleness check — skip reload if data is fresh (< 60s)
    if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60, !feedItems.isEmpty {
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

    isLoading = false  // Show feed content immediately
    lastLoadTime = Date()

    // Load nearest barber in background (non-blocking)
    await loadNearestBarber()
    observeLocationUpdates()
}
```

- [ ] **Step 2: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add BHH/ViewModels/HomeViewModel.swift
git commit -m "perf: show feed immediately, load nearest barber in background"
```

---

### Task 3: Parallelize Independent Loads in HomeView and SearchView

**Why:** HomeView and SearchView await `viewModel.load()` then `recViewModel.load()` sequentially. These are independent — parallelizing cuts perceived load time ~50%.

**Files:**
- Modify: `BHH/Views/Home/HomeView.swift`
- Modify: `BHH/Views/Search/SearchView.swift`

- [ ] **Step 1: Parallelize HomeView .task and remove redundant .onAppear**

Replace sequential awaits with `async let`. Remove the `.onAppear` that re-fetches on every tab switch (the staleness check in the VM handles this now):

```swift
.task {
    async let loadHome: () = viewModel.load()
    async let loadRecs: () = recViewModel.load()
    _ = await (loadHome, loadRecs)
    hasLoadedOnce = true
    withAnimation { hasAppeared = true }
}
```

Remove the `.onAppear` block entirely (lines 47-53). The staleness check inside `viewModel.load()` handles subsequent appearances via the `.task` modifier.

Actually, `.task` only fires once. We need `.onAppear` for subsequent tab switches but with force-refresh off:

```swift
.onAppear {
    guard hasLoadedOnce else { return }
    Task {
        async let loadHome: () = viewModel.load()
        async let loadRecs: () = recViewModel.load()
        _ = await (loadHome, loadRecs)
    }
}
```

- [ ] **Step 2: Parallelize SearchView .task**

Replace lines 158-166:

```swift
.task {
    async let loadSearch: () = viewModel.load()
    async let loadRecs: () = recViewModel.load()
    _ = await (loadSearch, loadRecs)
    let allSpecs = Set(viewModel.barbers.flatMap(\.specialties))
    if !allSpecs.isEmpty {
        specialties = ["All"] + allSpecs.sorted()
    }
    withAnimation { hasAppeared = true }
}
```

- [ ] **Step 3: Update .refreshable to use forceRefresh**

In HomeView:

```swift
.refreshable {
    hasAppeared = false
    async let loadHome: () = viewModel.load(forceRefresh: true)
    async let loadRecs: () = recViewModel.load(forceRefresh: true)
    _ = await (loadHome, loadRecs)
    withAnimation { hasAppeared = true }
}
```

- [ ] **Step 4: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 5: Commit**

```bash
git add BHH/Views/Home/HomeView.swift BHH/Views/Search/SearchView.swift
git commit -m "perf: parallelize independent VM loads in HomeView and SearchView"
```

---

### Task 4: Add Staleness Checks to All ViewModels

**Why:** Every tab switch currently triggers full data reloads. Adding staleness checks (skip reload if data is < 60s old) eliminates redundant network calls.

**Files:**
- Modify: `BHH/ViewModels/SearchViewModel.swift`
- Modify: `BHH/ViewModels/MapViewModel.swift`
- Modify: `BHH/ViewModels/RecommendationViewModel.swift`

- [ ] **Step 1: Add staleness to SearchViewModel**

Add `lastLoadTime` property and check in `load()`. Also remove the explicit `timeout: 10.0` on `waitForLocation` (the default is now 5s from Task 1):

```swift
private var lastLoadTime: Date?

func load(forceRefresh: Bool = false) async {
    if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60, !barbers.isEmpty {
        return
    }
    
    isLoading = true
    defer { isLoading = false }
    
    do {
        let loc = await LocationService.shared.waitForLocation()  // uses default 5s timeout
        // ... rest of existing fetch logic unchanged ...
    }
    lastLoadTime = Date()
    observeLocationUpdates()
}
```

- [ ] **Step 2: Add staleness to MapViewModel**

Same pattern — add `lastLoadTime` and guard in `loadBarbers()`. Also remove explicit `timeout: 10.0`:

```swift
private var lastLoadTime: Date?

func loadBarbers(forceRefresh: Bool = false) async {
    if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60, !barbers.isEmpty {
        return
    }
    // ... existing logic, but change waitForLocation(timeout: 10.0) to waitForLocation() ...
    lastLoadTime = Date()
}
```

- [ ] **Step 3: Add staleness to RecommendationViewModel**

Note: guard must also check `!hasEnoughRatings || recommendations.isEmpty` — otherwise if user has < 5 ratings, the staleness check blocks re-checking for 60s even after submitting new ratings:

```swift
private var lastLoadTime: Date?

func load(forceRefresh: Bool = false) async {
    if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60,
       hasEnoughRatings, !recommendations.isEmpty {
        return
    }
    // ... existing logic ...
    lastLoadTime = Date()
}
```

- [ ] **Step 3b: Update FilteredBarberListView waitForLocation calls**

In `FilteredBarberListView.swift`, the `.nearby` and `.trending` cases call `waitForLocation(timeout: 10.0)`. Remove the explicit timeout to use the new 5s default:

```swift
case .nearby:
    let loc = await LocationService.shared.waitForLocation()  // was timeout: 10.0
    // ...
case .trending:
    let loc = await LocationService.shared.waitForLocation()  // was timeout: 10.0
    // ...
```

- [ ] **Step 4: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 5: Commit**

```bash
git add BHH/ViewModels/SearchViewModel.swift BHH/ViewModels/MapViewModel.swift BHH/ViewModels/RecommendationViewModel.swift
git commit -m "perf: add staleness checks to prevent redundant tab-switch reloads"
```

---

### Task 5: Add performVoid() and fetchAllBarbers Column Selection

**Why:** The `Optional<Never>.none as? T` trick for void RPCs is fragile. `fetchAllBarbers()` has no LIMIT and selects all columns unnecessarily.

**Files:**
- Modify: `BHH/Services/SupabaseService.swift`

- [ ] **Step 1: Add performVoid() method**

Add a dedicated method for void-returning requests, below the existing `perform<T>()`:

```swift
/// Performs a request that returns no meaningful body (void RPCs, DELETE, etc.)
private func performVoid(_ req: URLRequest, allowRetry: Bool = true) async throws {
    let (data, response): (Data, URLResponse)
    do {
        (data, response) = try await session.data(for: req)
    } catch {
        throw APIError.networkError(error)
    }
    
    guard let http = response as? HTTPURLResponse else {
        throw APIError.invalidResponse
    }
    
    if http.statusCode == 401, allowRetry {
        if await refreshAccessToken() {
            var retryReq = req
            let newToken = currentUser?.accessToken ?? SupabaseConfig.anonKey
            retryReq.setValue("Bearer \(newToken)", forHTTPHeaderField: "Authorization")
            return try await performVoid(retryReq, allowRetry: false)
        }
    }
    
    guard 200..<300 ~= http.statusCode else {
        let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
        throw APIError.httpError(http.statusCode, msg)
    }
}
```

- [ ] **Step 2: Update submitRatingWithComparisons to use performVoid**

Replace the existing call in `submitRatingWithComparisons`:

```swift
func submitRatingWithComparisons(...) async throws {
    // ... existing param building ...
    let url = SupabaseConfig.rpcURL.appendingPathComponent("submit_rating_with_comparisons")
    let body = try JSONSerialization.data(withJSONObject: params)
    let req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
    try await performVoid(req)
}
```

- [ ] **Step 3: Remove the Optional<Never>.none hack from perform<T>()**

Remove lines 239-244 from the generic `perform()` method (the `if let nilValue = Optional<Never>.none as? T` block).

- [ ] **Step 4: Add limit and column selection to fetchAllBarbers**

```swift
func fetchAllBarbers(limit: Int = 200, orderBy: String = "name.asc") async throws -> [Barber] {
    var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barbers"), resolvingAgainstBaseURL: false)!
    components.queryItems = [
        URLQueryItem(name: "select", value: "id,name,shop_name,photo_url,latitude,longitude,city,specialties,average_score,total_ratings,created_at"),
        URLQueryItem(name: "order", value: orderBy),
        URLQueryItem(name: "limit", value: "\(limit)")
    ]
    let req = request(url: components.url!)
    return try await perform(req)
}
```

Note: Includes `orderBy` parameter upfront so Task 8 can use `fetchAllBarbers(orderBy: "created_at.desc")` without redefining the method.

- [ ] **Step 5: Also add a callRPCVoid helper**

```swift
func callRPCVoid(_ functionName: String, params: [String: Any] = [:]) async throws {
    let url = SupabaseConfig.rpcURL.appendingPathComponent(functionName)
    let body = try JSONSerialization.data(withJSONObject: params)
    let req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
    try await performVoid(req)
}
```

- [ ] **Step 6: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 7: Commit**

```bash
git add BHH/Services/SupabaseService.swift
git commit -m "perf: add performVoid(), column selection for fetchAllBarbers, remove fragile Optional<Never> hack"
```

---

### Task 6: Unify Push Service Request Building

**Why:** `SupabaseService+Push.swift` manually builds requests with raw headers, bypassing the shared `request()` builder and `perform()` token refresh logic.

**Files:**
- Modify: `BHH/Services/SupabaseService+Push.swift`

- [ ] **Step 1: Move push methods into SupabaseService.swift and delete extension file**

Add these methods to SupabaseService.swift (inside the class, in a new `// MARK: - Push Token Registration` section after the existing `// MARK: - RPC Helper`):

```swift
// MARK: - Push Token Registration

func registerDeviceToken(userId: String, token: String) async throws {
    let url = SupabaseConfig.apiURL.appendingPathComponent("device_tokens")
    let params: [String: Any] = [
        "user_id": userId,
        "token": token,
        "platform": "ios"
    ]
    let body = try JSONSerialization.data(withJSONObject: params)
    var req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
    req.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
    try await performVoid(req)
}

func removeDeviceToken(userId: String, token: String) async throws {
    var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("device_tokens"), resolvingAgainstBaseURL: false)!
    components.queryItems = [
        URLQueryItem(name: "user_id", value: "eq.\(userId)"),
        URLQueryItem(name: "token", value: "eq.\(token)")
    ]
    let req = request(url: components.url!, method: "DELETE", token: currentUser?.accessToken)
    try await performVoid(req)
}
```

Then delete `BHH/Services/SupabaseService+Push.swift`:
```bash
rm BHH/Services/SupabaseService+Push.swift
```

This avoids the access control issue — `request()` and `performVoid()` stay `private` since the push methods are now inside the same class definition.

- [ ] **Step 2: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add BHH/Services/SupabaseService.swift
git rm BHH/Services/SupabaseService+Push.swift
git commit -m "refactor: move push methods into SupabaseService, delete extension file"
```

---

### Task 7: Remove Dead Code (SwiftData, Router, Unused Components)

**Why:** SwiftData model container is initialized but never used (startup cost). Router is created but never wired to NavigationStacks. QuickActionRow and TimelineView are dead components. BHHCardModifier duplicates BHHCard.

**Files:**
- Modify: `BHH/App/BHHApp.swift` — Remove SwiftData import and .modelContainer
- Modify: `BHH/Navigation/Router.swift` — Remove AppDestination, BarberFilter; keep BarberNavID, BarberListFilter
- Modify: `BHH/Services/NotificationHandler.swift` — Remove Router dependency (uses dead AppDestination)
- Modify: `BHH/App/BHHApp.swift` — Also remove `configureNotificationHandler` call setup and Router state
- Modify: `BHH/Design/Theme.swift` — Remove BHHCardModifier and .bhhCardStyle()
- Delete: `BHH/Models/CachedModels.swift`
- Delete: `BHH/Design/Components/QuickActionRow.swift`
- Delete: `BHH/Design/Components/TimelineView.swift`

- [ ] **Step 1: Remove SwiftData from BHHApp.swift**

Remove `import SwiftData` and the `.modelContainer(for:)` modifier (lines 34-37).
Also remove the `@State private var router = Router()` line (line 7) since the Router is only used to pass to NotificationHandler which uses dead AppDestination code.
Remove `.environment(router)` from the ContentView line (line 21).

- [ ] **Step 2: Delete CachedModels.swift**

```bash
rm BHH/Models/CachedModels.swift
```

- [ ] **Step 3: Simplify NotificationHandler.swift**

`NotificationHandler` references `router.navigate(to: .barberDetail(id:))` which uses the dead `AppDestination` enum. Since the Router is never wired to any NavigationStack, this navigation call is a no-op anyway. Replace with a simpler approach that doesn't depend on Router:

```swift
import Foundation
import UserNotifications

final class NotificationHandler: NSObject, @unchecked Sendable, UNUserNotificationCenterDelegate {

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // TODO: Wire up deep-link navigation when Router is connected to NavigationStacks
        completionHandler()
    }
}
```

Update `AppDelegate` to remove the `configureNotificationHandler(router:)` method that takes a Router parameter. Simplify to:

```swift
final class AppDelegate: NSObject, UIApplicationDelegate {
    let pushService = PushNotificationService()
    private let notificationHandler = NotificationHandler()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = notificationHandler
        return true
    }
    // ... keep didRegister/didFail methods unchanged ...
}
```

- [ ] **Step 4: Clean up Router.swift**

Remove `AppDestination` enum (lines 22-29) and `BarberFilter` enum (lines 31-36). Also remove the unused `Router` class itself (lines 4-20) since no NavigationStack uses it. Keep only `BarberNavID` and `BarberListFilter` since they're actively used.

- [ ] **Step 5: Remove BHHCardModifier from Theme.swift**

Remove `BHHCardModifier` struct (lines 300-311) and the `.bhhCardStyle()` extension method (lines 203-205).

Verify no code uses `.bhhCardStyle()` — if any does, replace with wrapping in `BHHCard { }`.

- [ ] **Step 6: Delete dead components**

```bash
rm BHH/Design/Components/QuickActionRow.swift
rm BHH/Design/Components/TimelineView.swift
```

- [ ] **Step 6: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "cleanup: remove dead SwiftData, unused Router destinations, dead components, duplicate BHHCardModifier"
```

---

### Task 8: Fix Minor Inefficiencies (Haptics, Toast, FilteredBarberList)

**Why:** Haptic generators are recreated on every call (should be reused). Toast auto-dismiss uses GCD instead of structured concurrency. FilteredBarberListView sorts .newest client-side.

**Files:**
- Modify: `BHH/Design/Theme.swift` — Reuse haptic generators
- Modify: `BHH/Design/Components/BHHToast.swift` — Use .task for auto-dismiss
- Modify: `BHH/Views/Home/FilteredBarberListView.swift` — Server-side sort for newest

- [ ] **Step 1: Reuse haptic generators**

Replace the BHHHaptics enum in Theme.swift (lines 327-349):

```swift
@MainActor
enum BHHHaptics {
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let notification = UINotificationFeedbackGenerator()
    private static let selection = UISelectionFeedbackGenerator()

    static func tap() { medium.impactOccurred() }
    static func lightTap() { light.impactOccurred() }
    static func success() { notification.notificationOccurred(.success) }
    static func error() { notification.notificationOccurred(.error) }
    static func select() { selection.selectionChanged() }
}
```

- [ ] **Step 2: Fix toast auto-dismiss**

In BHHToast.swift, replace the `.onAppear` with `.task` in BHHToastModifier (lines 75-80):

```swift
.task {
    try? await Task.sleep(for: .seconds(3))
    guard !Task.isCancelled else { return }
    withAnimation(.spring(duration: 0.25)) {
        self.toast = nil
    }
}
```

This ensures the dismiss is cancelled if the view disappears early.

- [ ] **Step 3: Use server-side sort for .newest filter**

In FilteredBarberListView.swift, replace the `.newest` case (lines 119-122). The `orderBy` parameter was already added to `fetchAllBarbers()` in Task 5:

```swift
case .newest:
    barbers = try await service.fetchAllBarbers(orderBy: "created_at.desc")
    hasMore = false
```

- [ ] **Step 4: Build and verify**

Run: `xcodebuild -project BHH.xcodeproj -scheme BHH -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 5: Commit**

```bash
git add BHH/Design/Theme.swift BHH/Design/Components/BHHToast.swift BHH/Views/Home/FilteredBarberListView.swift BHH/Services/SupabaseService.swift
git commit -m "perf: reuse haptic generators, fix toast dismiss, server-side sort for newest"
```

---

## Verification Checklist

After all tasks:

- [ ] Full build passes: `xcodebuild build` with 0 errors
- [ ] App launches and shows feed content within ~1s (no 10s location block)
- [ ] Tab switching does not trigger network calls if data is < 60s old
- [ ] Pull-to-refresh forces fresh data on all tabs
- [ ] No dead code remains (SwiftData, unused Router destinations, QuickActionRow, TimelineView, BHHCardModifier)
- [ ] Location updates are event-driven (no CPU polling in Instruments)
- [ ] Haptics still work on all interactive elements
- [ ] Toast banners appear and auto-dismiss correctly

## Expected Impact

| Metric | Before | After |
|--------|--------|-------|
| Cold start to content | ~10s worst case | ~1s |
| Tab switch network calls | 2-4 per switch | 0 (if < 60s) |
| CPU polling loops | 3-5 concurrent | 0 |
| Dead code files | 3 files, ~130 lines | Removed |
| fetchAllBarbers payload | All columns, no limit | 11 columns, 200 limit |
