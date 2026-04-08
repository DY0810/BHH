# BHH Demo-Ready Plan

**Created:** 2026-04-03
**Goal:** Make the app demo-ready with proper login, working map, and persistent user settings.

---

## Phase 0: Discovery Summary

### Database State (Verified)
- **28 barbers** seeded, all with valid NYC coordinates (PostGIS `location` → generated `latitude`/`longitude` columns)
- **1 auth user**: `demo@example.com` (confirmed, created 2026-04-03)
- **1 profile row** for that user
- **0 ratings, 0 comparisons, 0 follows, 0 wishlists** — blank slate
- **12 RPC functions** deployed: `nearby_barbers`, `user_feed`, `user_rankings`, `barber_stats`, `recommended_barbers`, `taste_profile`, `taste_similarity`, `taste_match`, `handle_new_user`, `auto_confirm_user`, `notify_rating_created`, `set_updated_at`

### Current Auth Flow
- Auth is completely bypassed — `BHHApp.swift` calls `signInTestUser()` on launch
- `AuthView.swift` exists but is disconnected from the app
- Test user password was originally hardcoded in `signInTestUser()`
- `restoreSession()` exists in SupabaseService but is never called

### Location/Map Issues
- `MapViewModel.loadNearbyBarbers()` has a race condition: 2-second timeout for location permission, then falls back to hardcoded NYC
- `locationManager.requestPermission()` is not awaitable — code continues before user responds to the dialog
- All barbers are in NYC so the 5-mile radius from `nearby_barbers` RPC works IF user location resolves to NYC
- `ContentView` lazily loads MapTabView only when Map tab is first tapped

### Settings Persistence Issues
- **No user preferences exist** — no `@AppStorage`, no `UserDefaults`, no preference columns in `profiles` table
- `signOut()` calls `KeychainHelper.deleteAll()` — wipes all auth tokens
- All user data (ratings, rankings, wishlist, taste profile) lives in Supabase and survives logout already
- The real problem: user profile fields (display_name, bio, avatar_url) persist in Supabase but there's no UI to edit them, and the `.settings` Router case has no implementation
- SwiftData cache (`CachedBarber`, `CachedRating`) is not cleared on logout, which is correct

---

## Phase 1: Demo User & Auth Flow

**Goal:** Re-enable the login screen with preset credentials `demo@example.com` / `<DEMO_PASSWORD>`. User should see a login form, enter credentials, and get into the app.

### Tasks

#### 1.1 Update test user password in Supabase
- **What:** Change the demo account password via Supabase admin API
- **How:** Execute SQL to update `auth.users.encrypted_password` via `crypt()` for the demo account (see Supabase SQL editor).
- **Verify:** Sign in via Supabase auth endpoint with new credentials returns 200

#### 1.2 Re-enable AuthView in BHHApp.swift
- **What:** Restore the auth gate so the app shows `AuthView` when not authenticated, `ContentView` when authenticated
- **File:** `BHH/App/BHHApp.swift`
- **Changes:**
  - Remove `signInTestUser()` auto-call from `.task`
  - Restore `restoreSession()` call in `.task` to check for existing session
  - Add conditional rendering: `if service.isAuthenticated { ContentView() } else { AuthView() }`
  - Keep `isCheckingSession` state for the loading spinner during session restore
- **Verify:** App launches → shows AuthView (not auto-signed in)

#### 1.3 Pre-fill login credentials in AuthView
- **What:** For demo convenience, pre-fill the email/password fields with the test credentials
- **File:** `BHH/Views/Auth/AuthView.swift`
- **Changes:**
  - Set `@State private var email = "demo@example.com"`
  - Set `@State private var password = "<DEMO_PASSWORD>"`
  - Keep `isSignUp = false` (sign-up disabled)
  - Ensure the sign-in button calls `service.signIn(email:password:)` and updates auth state
- **Anti-pattern:** Do NOT auto-submit — user should press the sign-in button manually
- **Verify:** AuthView shows with pre-filled fields, pressing Sign In authenticates and shows ContentView

#### 1.4 Wire auth state changes to trigger UI updates
- **What:** Ensure `signIn()` and `signOut()` properly toggle between AuthView and ContentView
- **Files:** `BHHApp.swift`, `SupabaseService.swift`
- **Changes:**
  - After `signIn()` succeeds, `isAuthenticated` becomes true → SwiftUI re-renders to ContentView
  - After `signOut()`, `isAuthenticated` becomes false → SwiftUI re-renders to AuthView
  - `restoreSession()` should set `currentUser` on success (already implemented, just needs to be called)
- **Verify:** Sign in → see ContentView. Sign out (Profile tab) → see AuthView. Kill app → reopen → session restored → ContentView

### Verification Checklist
- [ ] App launches showing AuthView with pre-filled credentials
- [ ] Pressing Sign In with correct credentials navigates to ContentView
- [ ] Wrong password shows error message
- [ ] Sign out from Profile tab returns to AuthView
- [ ] Killing and re-opening app restores session (no login needed)

---

## Phase 2: Fix Location & Map

**Goal:** Make the map tab reliably show barber pins and center on available barbers.

### Tasks

#### 2.1 Fix location permission race condition
- **What:** The 2-second polling loop in `loadNearbyBarbers()` almost always times out before location arrives
- **File:** `BHH/ViewModels/MapViewModel.swift`
- **Changes:**
  - Instead of polling with `Task.sleep`, observe `location.currentLocation` reactively
  - On first load: request permission, then immediately use a sensible default (NYC since all barbers are there)
  - When location updates arrive later, re-center the map and re-fetch nearby barbers
  - Increase radius from 5 miles to 25 miles (or skip radius filtering entirely for MVP)
- **Anti-pattern:** Do NOT await location permission — it's non-blocking by design in iOS

#### 2.2 Make map work without user location
- **What:** Since all 28 barbers are in NYC, the map should show them regardless of user location
- **File:** `BHH/ViewModels/MapViewModel.swift`
- **Changes:**
  - On initial load, call `fetchAllBarbers()` directly (not `fetchNearbyBarbers()`) to guarantee pins appear
  - If user location is available, use `fetchNearbyBarbers()` as a refinement
  - Set the map region to fit all returned barber coordinates
- **Verify:** Map tab shows all 28 barber pins immediately on first load

#### 2.3 Remove lazy map loading
- **What:** Map currently requires tapping the tab first to trigger loading — causes jarring experience
- **File:** `BHH/App/ContentView.swift`
- **Changes:**
  - Remove the `hasSelectedMap` guard and "Tap to load map" placeholder
  - Always render `MapTabView()` in the Map tab
  - MapTabView's `.task` will fire on first appearance automatically
- **Verify:** Switching to Map tab shows barber pins immediately (no placeholder)

#### 2.4 Handle empty map state gracefully
- **What:** If `fetchNearbyBarbers()` fails and `fetchAllBarbers()` also fails, show a user-friendly message
- **File:** `BHH/Views/Map/MapTabView.swift`
- **Changes:**
  - If `barbers.isEmpty && !isLoading`, show an overlay with "No barbers found nearby" and a retry button
- **Verify:** Airplane mode → Map tab shows error state, not a blank map

### Verification Checklist
- [ ] Map tab shows barber pins immediately (no placeholder screen)
- [ ] All 28 barber pins visible in NYC area
- [ ] Tapping a pin shows barber name and navigates to detail
- [ ] Works in Simulator without setting a custom location
- [ ] Error state shown when network is unavailable

---

## Phase 3: Settings Persistence Across Login/Logout

**Goal:** User data (ratings, rankings, profile info) must not "reset" when logging out and back in.

### Root Cause
Server-side data (ratings, comparisons, wishlists, follows) already persists in Supabase — it survives logout. The perceived "reset" is likely because:
1. ViewModels hold data in-memory and re-fetch on each login
2. There's no settings/preferences UI, so users can't change profile fields
3. After logout + login, everything re-fetches fresh — which is correct behavior

### Tasks

#### 3.1 Verify server-side data survives logout/login cycle
- **What:** Confirm that ratings, comparisons, wishlists, and follows persist through sign-out → sign-in
- **How:** Manually test: rate a barber → sign out → sign in → check ratings still appear in Profile tab
- **Verify:** All user-generated content (ratings, wishlist, follows) intact after re-login

#### 3.2 Implement profile editing
- **What:** Users should be able to edit their display name, bio, and avatar — and see it persist
- **Files:**
  - Create `BHH/Views/Profile/EditProfileView.swift`
  - Update `BHH/ViewModels/ProfileViewModel.swift` with `updateProfile()` method
  - Update `BHH/Services/SupabaseService.swift` with `updateProfile()` API call
- **Changes:**
  - EditProfileView: form with text fields for display_name, bio
  - On save: PATCH to `profiles` table in Supabase
  - Navigate from ProfileView (edit button in nav bar)
- **Verify:** Edit display name → sign out → sign in → display name still shows the edited value

#### 3.3 Add user preferences to profiles table (if needed)
- **What:** If we need app-specific settings (e.g., notification preferences, search radius), add columns
- **Database:** `ALTER TABLE profiles ADD COLUMN preferences jsonb DEFAULT '{}';`
- **When:** Only if specific settings are identified as needed for the demo. Skip if not needed.
- **Anti-pattern:** Do NOT use UserDefaults for user-specific settings — they don't survive app deletion or device changes. Use Supabase.

#### 3.4 Preserve SwiftData cache across logout
- **What:** Ensure `CachedBarber` and `CachedRating` data is not cleared on logout
- **File:** `BHH/Services/SupabaseService.swift`
- **Current behavior:** `signOut()` does NOT clear SwiftData — only clears Keychain. This is already correct.
- **Verify:** Confirm no SwiftData clearing happens in signOut path

### Verification Checklist
- [ ] Rate a barber → sign out → sign in → rating appears in Profile rankings
- [ ] Add barber to wishlist → sign out → sign in → wishlist intact
- [ ] Edit display name → sign out → sign in → name persists
- [ ] Home feed shows previous activity after re-login
- [ ] No data loss across logout/login cycle

---

## Phase 4: Demo Data Seeding (Optional)

**Goal:** Pre-populate the demo user with some ratings and activity so the app doesn't look empty.

### Tasks

#### 4.1 Seed demo ratings
- **What:** Insert 5-8 ratings for the demo user to show the ranking/profile features
- **How:** SQL INSERT into `ratings` table with varied scores and sentiments
- **Verify:** Profile tab shows ranked barbers list on first login

#### 4.2 Seed demo comparisons
- **What:** Insert pairwise comparisons that correspond to the ratings
- **How:** SQL INSERT into `comparisons` table
- **Verify:** Elo scores are consistent with comparison history

#### 4.3 Seed demo wishlist
- **What:** Add 2-3 barbers to the demo user's wishlist
- **How:** SQL INSERT into `wishlists` table
- **Verify:** Profile tab shows "Want to Try" section with barbers

### Verification Checklist
- [ ] Profile shows ranked barbers with scores
- [ ] Wishlist section shows saved barbers
- [ ] Home feed shows the demo user's own activity
- [ ] Taste profile reflects rating patterns

---

## Execution Order

1. **Phase 1** first — without auth working, nothing else can be tested properly
2. **Phase 2** next — map is a core feature for the demo
3. **Phase 3** after — verify persistence once auth flow is working
4. **Phase 4** last — polish for demo presentation

Each phase is self-contained and can be verified independently before moving to the next.
