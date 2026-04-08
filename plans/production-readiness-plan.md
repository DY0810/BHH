# BHH Production Readiness Plan

> Generated: 2026-04-03 | Based on comprehensive 7-area audit of all 40 Swift files

---

## Audit Summary

7 parallel audits covered: Authentication, Rating/Elo, Map/Location, Search/Discovery, Profile/Social, Barber Detail/Data Model, Navigation/App Structure.

### What Works Well
- MVVM architecture with `@Observable` (Swift 6) is clean
- Elo rating algorithm is mathematically correct with intelligent matchmaking
- PostGIS `nearby_barbers` RPC exists and works in backend
- Wishlist, rankings, taste profile all use real Supabase data
- Design system is consistent (BHHTheme, glass effects, shimmer loaders)
- Loading states, empty states, and error handling are solid across all views
- 5-tab navigation works correctly with proper NavigationStack
- Session persistence via Keychain works

### Critical Issues Found
| # | Issue | Severity | Impact |
|---|-------|----------|--------|
| 1 | Auth bypassed — auto sign-in test user in DEBUG | CRITICAL | No user can register or log in |
| 2 | Sign-up disabled (`isSignUp = false`) | CRITICAL | New users blocked |
| 3 | No password reset flow | CRITICAL | Users locked out permanently |
| 4 | Hardcoded test credentials in source | CRITICAL | Security vulnerability |
| 5 | Text search is client-side only | HIGH | Won't scale past ~500 barbers |
| 6 | "Top Rated" filter doesn't sort (no avgScore field) | HIGH | Feature is broken |
| 7 | Location timeout 3s causes race condition | HIGH | Map/search fallback to all barbers ~80% of time |
| 8 | No pagination on any barber list | HIGH | Loads all 28+ barbers at once |
| 9 | No "Get Directions" button | MEDIUM | Missing key user action |
| 10 | No avatar upload in edit profile | MEDIUM | Edit screen misleads |
| 11 | No settings screen (Router defines it, no view) | MEDIUM | Missing feature |
| 12 | "Trending" label is misleading (just nearby) | MEDIUM | UX confusion |
| 13 | Dead code in SupabaseService | LOW | Maintenance burden |
| 14 | Router class defined but unused | LOW | Architecture inconsistency |

---

## Phase 0: Documentation & Backend Verification

**Goal:** Confirm all Supabase RPC functions exist and schema matches code expectations before any implementation.

### Tasks

1. **Verify all Supabase RPC functions exist**
   - Run SQL to list all functions: `SELECT routine_name FROM information_schema.routines WHERE routine_schema = 'public'`
   - Required RPCs: `nearby_barbers`, `barber_stats`, `user_rankings`, `user_feed`, `submit_rating_with_comparisons`, `profile_data`, `recommended_barbers`, `taste_profile`, `taste_match`
   - Document which exist and which are missing

2. **Verify Supabase table schemas**
   - Run: `SELECT table_name, column_name, data_type FROM information_schema.columns WHERE table_schema = 'public' ORDER BY table_name`
   - Confirm tables: `barbers`, `ratings`, `comparisons`, `profiles`, `wishlists`, `follows`, `device_tokens`
   - Confirm `barbers` has PostGIS `location` column with generated `latitude`/`longitude`

3. **Verify Row Level Security (RLS) policies**
   - Run: `SELECT tablename, policyname, cmd FROM pg_policies`
   - Confirm RLS is enabled on all user-data tables
   - Document any missing policies

4. **Verify Elo scaling matches**
   - Check if `submit_rating_with_comparisons` stores raw Elo or normalized 0-10
   - Client assumes: `elo = 1300 + score * 40` (RatingViewModel.swift:34)
   - Confirm this matches backend storage

### Verification
- [ ] All 9 RPCs exist and return expected shapes
- [ ] All 7 tables exist with correct columns
- [ ] RLS policies are enabled on user-data tables
- [ ] Elo scaling is consistent between client and server

### Anti-patterns
- Do NOT create migration files without verifying current state first
- Do NOT assume RPCs exist because the client calls them

---

## Phase 1: Authentication & Registration (CRITICAL)

**Goal:** Enable real user sign-up, sign-in, password reset, and proper session management.

**Files to modify:**
- `/Users/dyl/BHH/BHH/App/BHHApp.swift` (lines 25-29)
- `/Users/dyl/BHH/BHH/Views/Auth/AuthView.swift` (lines 4-7, 64-118)
- `/Users/dyl/BHH/BHH/Services/SupabaseService.swift` (lines 72-80, 85-117)

### Tasks

1. **Remove auth bypass**
   - `BHHApp.swift:25-29`: Remove `#if DEBUG` block that calls `signInTestUser()`
   - Always call `restoreSession()` regardless of build config
   - Keep `signInTestUser()` method but only expose via developer menu, not auto-called

2. **Remove hardcoded credentials**
   - `AuthView.swift:4-5`: Change default `email` and `password` to empty strings `""`
   - `SupabaseService.swift:72-80`: Keep `signInTestUser()` behind `#if DEBUG` but don't auto-call it

3. **Enable sign-up flow**
   - `AuthView.swift:6-7`: Change `isSignUp = false` to `@State private var isSignUp = false` (toggleable)
   - Add UI toggle between "Sign In" and "Create Account" modes
   - Wire sign-up button to `SupabaseService.signUp()` (already implemented at line 85)
   - Add email verification messaging after sign-up

4. **Implement password reset**
   - Add "Forgot Password?" button below sign-in form
   - Create `resetPassword(email:)` in SupabaseService using Supabase `recover` endpoint: `POST /auth/v1/recover` with `{"email": "..."}`
   - Show confirmation: "Check your email for reset link"

5. **Improve error messages**
   - `AuthView.swift:70-75`: Map HTTP error codes to user-friendly messages
   - 400 → "Invalid email or password"
   - 422 → "Account already exists" (on sign-up)
   - Network error → "No internet connection"

6. **Add basic onboarding after sign-up**
   - After successful sign-up + first sign-in, show location permission prompt with explanation
   - Text: "BHH finds barbers near you. Allow location access for the best experience."
   - Allow skipping (graceful fallback already exists)

### Verification
- [ ] Fresh app launch shows AuthView (not auto-logged-in)
- [ ] Can create new account with email/password
- [ ] Can sign in with existing account
- [ ] Wrong password shows error message
- [ ] "Forgot Password" sends recovery email
- [ ] Session persists across app restarts (Keychain)
- [ ] Sign out works and returns to AuthView

### Anti-patterns
- Do NOT remove the Keychain session persistence (it works correctly)
- Do NOT change the Supabase config/keys in this phase
- Do NOT add third-party auth (Google/Apple) in this phase — keep scope tight

---

## Phase 2: Location Reliability Fix (HIGH)

**Goal:** Make location-based features work reliably on real devices by fixing the race condition.

**Files to modify:**
- `/Users/dyl/BHH/BHH/Services/LocationService.swift` (lines 41-49)
- `/Users/dyl/BHH/BHH/ViewModels/HomeViewModel.swift`
- `/Users/dyl/BHH/BHH/ViewModels/SearchViewModel.swift`
- `/Users/dyl/BHH/BHH/ViewModels/MapViewModel.swift`
- `/Users/dyl/BHH/BHH/Views/Home/FilteredBarberListView.swift`

### Tasks

1. **Increase location timeout**
   - `LocationService.swift:41-49`: Change `waitForLocation(timeout:)` default from `3.0` to `10.0` seconds
   - This gives time for: permission dialog (1-2s) + first GPS fix (2-5s) + buffer

2. **Add reactive location reloading**
   - When `LocationService.currentLocation` becomes available AFTER initial timeout, notify ViewModels
   - Add a `@Published` or `AsyncStream` on LocationService that ViewModels can observe
   - When location arrives late, reload barber list with nearby query instead of showing all barbers

3. **Add location-denied UX**
   - In MapViewModel, HomeViewModel, SearchViewModel: when `waitForLocation()` returns nil AND `authorizationStatus == .denied`:
     - Show alert: "Location access is needed to find barbers near you. Enable in Settings."
     - Add "Open Settings" button that opens `UIApplication.openSettingsURLString`
   - When `authorizationStatus == .notDetermined`: show explanation before requesting

4. **Add "Get Directions" button to barber views**
   - `BarberDetailView.swift`: Add ActionButton after share button
   - `MapTabView.swift`: Add to bottom card
   - Implementation: `URL(string: "maps://?daddr=\(barber.latitude),\(barber.longitude)")`

### Verification
- [ ] First app launch: location permission dialog appears, then nearby barbers load
- [ ] Location denied: shows alert with "Open Settings" option
- [ ] Fallback to all barbers still works when location unavailable
- [ ] "Get Directions" opens Apple Maps with barber location
- [ ] Map centers on user location (not hardcoded NYC) when available

### Anti-patterns
- Do NOT remove the fallback to `fetchAllBarbers()` — it's the correct graceful degradation
- Do NOT make location mandatory — app should work (degraded) without it
- Do NOT add a blocking location modal that prevents app usage

---

## Phase 3: Search & Discovery Fixes (HIGH)

**Goal:** Fix broken sorting, add server-side search capability, and implement pagination.

**Files to modify:**
- `/Users/dyl/BHH/BHH/Models/Barber.swift`
- `/Users/dyl/BHH/BHH/ViewModels/SearchViewModel.swift`
- `/Users/dyl/BHH/BHH/Views/Home/FilteredBarberListView.swift`
- `/Users/dyl/BHH/BHH/Services/SupabaseService.swift`

### Tasks

1. **Fix "Top Rated" sorting**
   - Option A (preferred): Create Supabase RPC `top_rated_barbers` that returns barbers ordered by average rating
   - Option B: Add `avg_score` to barbers table as a materialized/computed column, fetch and sort
   - `FilteredBarberListView.swift:80-81`: Replace `fetchAllBarbers()` with the new sorted query
   - May need to add `avgScore: Double?` field to `Barber.swift` model

2. **Add server-side text search**
   - Create Supabase RPC `search_barbers(query, lat, lng)` using `ilike` or `to_tsvector`/`to_tsquery`
   - Add `searchBarbers(query:)` method to SupabaseService
   - `SearchViewModel.swift`: Call server search when `searchText.count >= 2`, debounced 300ms
   - Keep client-side filter as instant preview while server results load

3. **Implement pagination**
   - Add `limit` and `offset` parameters to `fetchAllBarbers()` and `fetchNearbyBarbers()`
   - Default: `limit: 20, offset: 0`
   - Add `@State private var offset = 0` and `@State private var hasMore = true` to ViewModels
   - In LazyVStack, add `.onAppear` on last item to trigger next page load
   - Show `ProgressView()` at bottom while loading next page

4. **Fix "Trending" label**
   - `SearchView.swift:90`: Rename "Trending Near You" to "Near You" or "Nearby Barbers"
   - OR implement actual trending: create RPC that returns barbers with most ratings in last 7 days

5. **Add distance sorting option**
   - In SearchView, add sort picker: "Nearest", "Top Rated", "Newest"
   - "Nearest" uses `nearby_barbers` RPC (already sorted by distance)
   - "Top Rated" uses new `top_rated_barbers` RPC
   - "Newest" sorts by `createdAt` descending

### Verification
- [ ] "Top Rated" shows barbers sorted by average score (highest first)
- [ ] Text search returns relevant results from server
- [ ] Scrolling past 20 barbers loads next page
- [ ] "Near You" section shows actually nearby barbers
- [ ] Sort options work correctly

### Anti-patterns
- Do NOT remove client-side filtering entirely — keep it for instant preview
- Do NOT fetch all barbers then sort client-side for "Top Rated" — use server query
- Do NOT add pagination to map view (map should show all nearby pins)

---

## Phase 4: Profile & Social Completeness (MEDIUM)

**Goal:** Complete the profile experience with avatar upload, settings screen, and follow management.

**Files to modify:**
- `/Users/dyl/BHH/BHH/Views/Profile/EditProfileView.swift`
- `/Users/dyl/BHH/BHH/Views/Profile/ProfileView.swift`
- `/Users/dyl/BHH/BHH/Services/SupabaseService.swift`
- New file: `Views/Profile/SettingsView.swift`

### Tasks

1. **Implement avatar upload**
   - `EditProfileView.swift`: Add `PhotosPicker` (iOS 16+) to avatar area
   - Add `uploadAvatar(imageData:)` to SupabaseService using Supabase Storage
   - Upload to bucket `avatars/{userId}.jpg`
   - Update `profiles.avatar_url` with public URL after upload
   - Show loading indicator during upload

2. **Create Settings screen**
   - New file: `SettingsView.swift`
   - Sections:
     - Account: Email display (read-only), Change Password link, Delete Account
     - Notifications: Toggle push notifications on/off
     - About: App version, Terms of Service, Privacy Policy links
     - Sign Out button (move from ProfileView toolbar)
   - Wire from ProfileView via NavigationLink or toolbar button

3. **Add follow/unfollow UI**
   - On BarberDetailView: Add "Follow" / "Following" toggle button
   - Track follow state: `isFollowing` boolean, check on load
   - Add `followBarber()` / `unfollowBarber()` to SupabaseService
   - Update ProfileView follower/following counts after toggle
   - Feed ("Follow barbers to see activity here") becomes functional

4. **Display bio on ProfileView**
   - `ProfileView.swift`: Show `viewModel.profile?.bio` below username (currently only in edit)

### Verification
- [ ] Can select photo from library and upload as avatar
- [ ] Avatar appears on profile and in navigation
- [ ] Settings screen accessible from profile
- [ ] Can follow/unfollow barbers
- [ ] Following a barber shows their activity in feed
- [ ] Bio visible on profile view

### Anti-patterns
- Do NOT implement social login (Google/Apple Sign-In) in this phase
- Do NOT add profile sharing/deep linking yet
- Do NOT build a full notification preferences system — just a global toggle

---

## Phase 5: Data Quality & Polish (MEDIUM)

**Goal:** Clean up dead code, seed production data, and fix remaining UX issues.

**Files to modify:**
- `/Users/dyl/BHH/BHH/Services/SupabaseService.swift`
- `/Users/dyl/BHH/BHH/Views/Search/SearchView.swift`
- Supabase dashboard (data seeding)

### Tasks

1. **Remove dead code**
   - `SupabaseService.swift:308-321`: Remove unused `submitRating()` and `submitComparison()` methods (superseded by `submitRatingWithComparisons()`)
   - Verify and potentially remove: `fetchBarbers(ids:)`, `fetchProfile(userId:)`, `fetchTasteMatch()` if truly unused
   - Remove or properly integrate unused `Router` class

2. **Seed barber photos in database**
   - Upload barber photos to Supabase Storage
   - Update `barbers.photo_url` for all 28 barbers with real URLs
   - Verify photos load in app (AvatarView already handles async loading)

3. **Make specialty list dynamic**
   - `SearchView.swift:8`: Replace hardcoded `["All", "Fades", "Lineups", "Beards", "Classic", "Textured"]`
   - Option A: Fetch distinct specialties from `barbers` table on load
   - Option B: Create `specialties` config table in Supabase
   - Cache locally to avoid repeated fetches

4. **Add search debouncing**
   - `SearchViewModel.swift`: Add 300ms debounce on `searchText` changes
   - Prevents excessive filtering on every keystroke
   - Use `Task` with `try await Task.sleep(for: .milliseconds(300))` pattern

5. **Improve barber card information**
   - Add average rating display on barber cards in search results (currently missing)
   - Requires `avgScore` field from Phase 3 Task 1

### Verification
- [ ] No dead code methods remain in SupabaseService
- [ ] All 28 barbers show real photos (not placeholder icons)
- [ ] Specialty filter list loads dynamically
- [ ] Search feels responsive with debouncing
- [ ] Barber cards show average rating

### Anti-patterns
- Do NOT delete sample data in `Barber.swift` — it's used for SwiftUI previews
- Do NOT change the Barber model's CodingKeys unless the database column names change
- Do NOT add fields to the model without confirming they exist in the database

---

## Phase 6: Final Verification

**Goal:** End-to-end testing of all features in release build configuration.

### Tasks

1. **Full auth flow test**
   - Fresh install → see AuthView
   - Create account → verify email → sign in
   - Close app → reopen → auto-signed-in (session restore)
   - Sign out → see AuthView
   - Forgot password → receive email → reset → sign in

2. **Location flow test**
   - Fresh install → grant location → nearby barbers load
   - Deny location → shows all barbers with alert
   - Enable location in Settings → app reloads nearby barbers

3. **Rating flow test**
   - Select barber → rate (sentiment → comparisons → tags)
   - Rankings update on profile
   - Rate 5+ barbers → recommendations appear in search
   - Taste profile appears after 3+ ratings

4. **Search & discovery test**
   - Text search returns relevant results
   - Specialty filters work
   - "Top Rated" shows highest-rated first
   - "Nearest" shows closest first
   - Pagination loads more barbers on scroll

5. **Profile test**
   - Edit name/bio saves correctly
   - Upload avatar persists
   - Wishlist add/remove from barber detail
   - Rankings display matches rating history

6. **Security checklist**
   - No hardcoded credentials in release build
   - RLS policies prevent cross-user data access
   - API keys are Supabase anon keys (acceptable for client)
   - Keychain storage is secure

### Verification
- [ ] All 5 tabs functional
- [ ] No crashes in 30-minute test session
- [ ] All data persists across app restarts
- [ ] Error states display correctly (airplane mode test)
- [ ] Empty states display correctly (new account with no ratings)

---

## Execution Order & Dependencies

```
Phase 0 (Backend Verification)
    ↓
Phase 1 (Auth) ──────────────┐
    ↓                         │
Phase 2 (Location)            │ Can run in parallel
    ↓                         │
Phase 3 (Search/Discovery) ───┘
    ↓
Phase 4 (Profile/Social)
    ↓
Phase 5 (Data Quality)
    ↓
Phase 6 (Final Verification)
```

**Phases 1-3 can be partially parallelized** since they touch different files. Phase 4 depends on auth working (Phase 1). Phase 5 depends on search fixes (Phase 3). Phase 6 depends on everything.

---

## Files Changed Per Phase

| Phase | Files Modified | Files Created |
|-------|---------------|---------------|
| 0 | None (SQL queries only) | None |
| 1 | BHHApp.swift, AuthView.swift, SupabaseService.swift | None |
| 2 | LocationService.swift, HomeViewModel.swift, SearchViewModel.swift, MapViewModel.swift, FilteredBarberListView.swift, BarberDetailView.swift, MapTabView.swift | None |
| 3 | Barber.swift, SearchViewModel.swift, FilteredBarberListView.swift, SupabaseService.swift, SearchView.swift | Supabase RPCs |
| 4 | EditProfileView.swift, ProfileView.swift, SupabaseService.swift, BarberDetailView.swift | SettingsView.swift |
| 5 | SupabaseService.swift, SearchView.swift | None |
| 6 | None (testing only) | None |
