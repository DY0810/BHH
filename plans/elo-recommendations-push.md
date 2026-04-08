# Blueprint: Elo Wiring, Recommendation Engine & Push Notifications

> **Objective**: Wire the existing Elo algorithm to the rating UI, build a collaborative filtering recommendation engine, and add push notifications for social activity.
>
> **Project**: BHH (Beli for Barbers) — iOS 17+ SwiftUI app with Supabase backend
> **Supabase Project ID**: `<REDACTED>`
> **Total Steps**: 9 (split for reviewability)
> **Estimated Scope**: ~18 files modified, ~6 new files, 3 new DB migrations, 2 Edge Functions

---

## Dependency Graph

```
Step 1 (Wire Elo to UI)
    │
    ├──→ Step 2a (Wire Home + Search Views)
    ├──→ Step 2b (Wire Map + Barber Detail)
    ├──→ Step 2c (Create ProfileViewModel + wire Profile)
    │
    └──→ Step 3 (Recommendation DB + RPC) ← uses SupabaseService+Recommendations.swift
              │
              ├──→ Step 4 (Taste Profile in ProfileView) — depends on 2c, 3
              │
              └──→ Step 5 (Recommendation UI in Home/Search) — depends on 2a, 3
                        │
              ┌─────────┴─────────┐
              │                   │
         Step 6 (Push          Step 7 (Push
          Backend + migration)  iOS Client)
```

**Parallel opportunities**: Steps 2a/2b/2c/3 are all independent after Step 1. Steps 4+5 are independent of each other. Steps 6+7 can be developed in parallel (but Step 7 testing requires Step 6's migration).

**File ownership** (prevents merge conflicts):
- Steps 2a/2b/2c: modify `SupabaseService.swift` (add view-specific fetch methods)
- Step 3: creates **new file** `SupabaseService+Recommendations.swift` (extension, no conflict)
- Step 7: creates **new file** `SupabaseService+Push.swift` (extension, no conflict)

---

## Step 1: Wire Elo Rating Engine to Rating Flow UI

**Why**: The Elo algorithm (`RatingEngine.swift`) is complete but the `RatingFlowView` uses `Barber.samples.randomElement()!` for opponents and `dismiss()` for submission. This step connects real logic.

### Context Brief
- `RatingEngine.swift` at `/BHH/Services/RatingEngine.swift` — complete Elo with K=32, opponent selection, 0-10 normalization
- `RatingViewModel.swift` at `/BHH/ViewModels/RatingViewModel.swift` — has `startRating()`, `getOpponents()`, `recordComparison()`, `submitRating()` all implemented
- `RatingFlowView.swift` at `/BHH/Views/Rating/RatingFlowView.swift` — 3-step UI, opponent selection stubbed at line 155, submit stubbed at line 254
- `RateTabView.swift` at `/BHH/Views/Rating/RateTabView.swift` — uses `Barber.samples` hardcoded

### Tasks

1. **Modify `RatingFlowView.swift`**:
   - Add `@State private var viewModel = RatingViewModel()` (or accept via init)
   - **REMOVE duplicate @State**: delete local `comparisonIndex`, `selectedSentiment`, `reviewText`, `selectedTags` — bind directly to `viewModel.comparisonIndex`, `viewModel.currentSentiment`, `viewModel.reviewText`, `viewModel.selectedTags` instead. Use `@Bindable var viewModel` for two-way binding.
   - Replace `Barber.samples.randomElement()!` (line ~155) with opponents from `viewModel.getOpponents(for: barber.id)`
   - **Handle <4 opponents** (first-time user scenario): set `totalComparisons = min(4, opponents.count)`. If 0 opponents, skip comparison step entirely (sentiment → details).
   - Need to load actual barber objects for opponent IDs — add a `opponents: [Barber]` state variable populated from SupabaseService
   - In Step 1 (sentiment), call `viewModel.startRating(barber: barber, sentiment: sentiment)`
   - In Step 2 (comparison), call `viewModel.recordComparison(winnerId:, loserId:)` on each tap
   - In Step 3 (submit), call `await viewModel.submitRating(barberId: barber.id)` directly (no sync needed since view binds to VM properties)
   - Show loading state during submission (`viewModel.isSubmitting`)
   - Dismiss on success, show error on failure

2. **Modify `RateTabView.swift`**:
   - Add `@State private var viewModel = RatingViewModel()`
   - Call `viewModel.loadRankings()` in `.task {}`
   - Replace hardcoded `Barber.samples` ranking list with `viewModel.rankings`
   - Pass `viewModel` to `RatingFlowView` or use `@Environment`

3. **Add `fetchBarbers(ids:)` to `SupabaseService.swift`**:
   - New method to fetch multiple barbers by ID array (for opponent display)
   - Use PostgREST `id=in.(id1,id2,id3)` filter syntax

### Verification
```
- [ ] Rating flow uses real opponents from Elo engine (not random samples)
- [ ] Comparisons are recorded to Supabase `comparisons` table
- [ ] Final rating with Elo-derived score saved to `ratings` table
- [ ] Ranked list on Rate tab reflects new ratings after submission
- [ ] Score normalization: top barber always shows 10.0
```

### Exit Criteria
RatingFlowView performs real pairwise comparisons against the user's existing rated barbers, persists all data to Supabase, and the ranked list updates immediately after.

---

## Step 2a: Wire Home + Search Views (parallel with Steps 2b, 2c, 3)

**Why**: Home and Search tabs display hardcoded sample data. These are read-heavy, low-risk views to wire first.

### Context Brief
- `HomeView.swift` — shows `FeedItem.samples`, `HomeViewModel` exists at `/BHH/ViewModels/HomeViewModel.swift`
- `SearchView.swift` — shows `Barber.samples`, `SearchViewModel` exists at `/BHH/ViewModels/SearchViewModel.swift`

### Tasks

1. **Wire `HomeView` to `HomeViewModel`**:
   - Add `@State private var viewModel = HomeViewModel()`
   - Replace `FeedItem.samples` with `viewModel.feedItems` mapped to view-layer models
   - Bind nearest barber card to `viewModel.nearestBarber`
   - Add `.task { await viewModel.load() }` and pull-to-refresh
   - Show skeleton/loading states; empty state if no follows yet

2. **Wire `SearchView` to `SearchViewModel`**:
   - Add `@State private var viewModel = SearchViewModel()`
   - Bind `searchText` to `viewModel.searchText`
   - Replace `Barber.samples` with `viewModel.filteredBarbers`
   - Load on appear: `.task { await viewModel.load() }`

### Verification
```
- [ ] Home feed loads real activity from followed users (empty state if no follows)
- [ ] Search loads all barbers from Supabase and filters client-side
- [ ] No Barber.samples or FeedItem.samples references in HomeView or SearchView
```

### Exit Criteria
Home and Search tabs display live Supabase data with proper loading and empty states.

---

## Step 2b: Wire Map + Barber Detail Views (parallel with Steps 2a, 2c, 3)

**Why**: Map involves PostGIS queries and Barber Detail needs the `barber_stats` RPC.

### Context Brief
- `MapTabView.swift` — shows `Barber.samples` pins, `MapViewModel` exists at `/BHH/ViewModels/MapViewModel.swift`
- `BarberDetailView.swift` — shows hardcoded scores 8.7/8.2, `barber_stats` RPC is deployed

### Tasks

1. **Wire `MapTabView` to `MapViewModel`**:
   - Add `@State private var viewModel = MapViewModel()`
   - Replace `Barber.samples` with `viewModel.barbers`
   - Bind `position` to `viewModel.cameraPosition`
   - Call `viewModel.startLocationTracking()` and `viewModel.loadNearbyBarbers()` on appear

2. **Wire `BarberDetailView` to live data**:
   - Accept barber ID, fetch full barber + stats from Supabase
   - Replace hardcoded 8.7/8.2 with `BarberStats.avgScore` and `BarberStats.friendsAvgScore`
   - Add `fetchBarberReviews(barberId:)` to `SupabaseService` (query `ratings` table joined with `profiles`)
   - Show real reviews from ratings table

### Verification
```
- [ ] Map shows barber pins from PostGIS nearby query (not sample data)
- [ ] Barber detail shows real aggregate score and friends' average from barber_stats RPC
- [ ] Reviews section shows real ratings from Supabase
```

### Exit Criteria
Map and Barber Detail display live data. No hardcoded scores or sample barbers in view code.

---

## Step 2c: Create ProfileViewModel + Wire Profile View (parallel with Steps 2a, 2b, 3)

**Why**: Profile requires a new ViewModel and new SupabaseService endpoints for follower counts and wishlist.

### Context Brief
- `ProfileView.swift` — shows hardcoded stats (5 rated, 12 following), hardcoded taste profile
- No `ProfileViewModel` exists yet — must be created
- Existing endpoints: `fetchUserRankings(userId:)` for ranked list

### Tasks

1. **Create `ProfileViewModel.swift`** at `/BHH/ViewModels/ProfileViewModel.swift`:
   - Properties: `profile: UserProfile?`, `rankings: [RankedBarber]`, `wishlist: [Barber]`, `followerCount: Int`, `followingCount: Int`, `isLoading: Bool`
   - Methods: `load()` — fetches all data in parallel using `async let`
   - Use `SupabaseService.shared` for all calls

2. **Add new SupabaseService methods**:
   - `fetchFollowerCount(userId:) -> Int` — `SELECT count(*) FROM follows WHERE following_id = eq.{id}`
   - `fetchFollowingCount(userId:) -> Int` — `SELECT count(*) FROM follows WHERE follower_id = eq.{id}`
   - `fetchWishlist(userId:) -> [Barber]` — join wishlists with barbers table, filter by user_id

3. **Wire `ProfileView.swift`**:
   - Add `@State private var viewModel = ProfileViewModel()`
   - Replace hardcoded stats with `viewModel.followerCount`, `viewModel.followingCount`, `viewModel.rankings.count`
   - Replace hardcoded ranked list with `viewModel.rankings`
   - Replace hardcoded wishlist with `viewModel.wishlist`
   - Leave taste profile as hardcoded placeholder (Step 4 will replace it)

### Verification
```
- [ ] Profile shows real follower/following counts from Supabase
- [ ] Ranked list reflects actual user ratings
- [ ] Wishlist shows bookmarked barbers from wishlists table
- [ ] ProfileViewModel created at expected path
```

### Exit Criteria
Profile tab displays real user data. Taste profile remains placeholder (deferred to Step 4).

---

## Step 3: Recommendation Engine — Database & RPC (parallel with Step 2)

**Why**: The core recommendation feature. Uses collaborative filtering: find users with similar taste, predict how the current user would rate barbers they haven't tried.

### Context Brief
- `ratings` table has `user_id`, `barber_id`, `score` — the input for collaborative filtering
- Need: user similarity calculation, predicted score generation, taste profile extraction
- Supabase project: `<REDACTED>`

### Tasks

1. **Create migration: `create_recommendation_functions`**:

   ```sql
   -- User taste similarity (Pearson correlation on shared barber ratings)
   create or replace function public.taste_similarity(
     p_user_a uuid,
     p_user_b uuid
   ) returns double precision
   language sql stable
   set search_path = ''
   as $$
     with shared as (
       select
         a.score as score_a,
         b.score as score_b
       from public.ratings a
       join public.ratings b on a.barber_id = b.barber_id
       where a.user_id = p_user_a and b.user_id = p_user_b
     ),
     stats as (
       select
         avg(score_a) as avg_a, avg(score_b) as avg_b,
         count(*) as n
       from shared
     )
     select case
       when (select n from stats) < 3 then null  -- need 3+ shared ratings
       else (
         select
           sum((s.score_a - st.avg_a) * (s.score_b - st.avg_b)) /
           nullif(
             sqrt(sum(power(s.score_a - st.avg_a, 2))) *
             sqrt(sum(power(s.score_b - st.avg_b, 2))),
             0
           )
         from shared s, stats st
       )
     end;
   $$;

   -- Get recommended barbers for a user
   create or replace function public.recommended_barbers(
     p_user_id uuid,
     p_limit integer default 10
   ) returns table (
     barber_id uuid,
     barber_name text,
     barber_shop_name text,
     barber_photo_url text,
     barber_specialties text[],
     predicted_score numeric,
     recommender_count bigint
   )
   language sql stable
   set search_path = ''
   as $$
     with similar_users as (
       -- Find users who rated 3+ same barbers
       select
         r2.user_id as similar_user_id,
         public.taste_similarity(p_user_id, r2.user_id) as similarity
       from public.ratings r2
       where r2.user_id != p_user_id
         and r2.barber_id in (select barber_id from public.ratings where user_id = p_user_id)
       group by r2.user_id
       having count(*) >= 3
     ),
     predictions as (
       select
         r.barber_id,
         round(
           sum(r.score * coalesce(su.similarity, 0)) /
           nullif(sum(abs(coalesce(su.similarity, 0))), 0),
           1
         ) as predicted_score,
         count(*) as recommender_count
       from public.ratings r
       join similar_users su on su.similar_user_id = r.user_id
       where r.barber_id not in (
         select barber_id from public.ratings where user_id = p_user_id
       )
       and su.similarity > 0.2  -- only positively correlated users
       group by r.barber_id
       having count(*) >= 2  -- at least 2 similar users rated this barber
     )
     select
       b.id as barber_id,
       b.name as barber_name,
       b.shop_name as barber_shop_name,
       b.photo_url as barber_photo_url,
       b.specialties as barber_specialties,
       p.predicted_score,
       p.recommender_count
     from predictions p
     join public.barbers b on b.id = p.barber_id
     order by p.predicted_score desc
     limit p_limit;
   $$;

   -- Taste profile: extract user's preference patterns
   create or replace function public.taste_profile(
     p_user_id uuid
   ) returns table (
     specialty text,
     avg_score numeric,
     count bigint
   )
   language sql stable
   set search_path = ''
   as $$
     select
       unnest(b.specialties) as specialty,
       round(avg(r.score), 1) as avg_score,
       count(*) as count
     from public.ratings r
     join public.barbers b on b.id = r.barber_id
     where r.user_id = p_user_id
     group by specialty
     order by avg_score desc;
   $$;

   -- Match percentage between two users
   create or replace function public.taste_match(
     p_user_a uuid,
     p_user_b uuid
   ) returns integer
   language sql stable
   set search_path = ''
   as $$
     select
       case
         when sim is null then null
         else greatest(0, least(100, round((sim + 1) * 50)::integer))
       end
     from (
       select public.taste_similarity(p_user_a, p_user_b) as sim
     ) t;
   $$;
   ```

2. **Create `SupabaseService+Recommendations.swift`** (new extension file — avoids merge conflicts with Steps 2a/2b/2c):
   - `fetchRecommendations(userId:limit:) -> [RecommendedBarber]`
   - `fetchTasteProfile(userId:) -> [TasteEntry]`
   - `fetchTasteMatch(userA:userB:) -> Int?`

3. **Create DTOs** (in `SupabaseService+Recommendations.swift`):
   - `RecommendedBarber`: barberId, barberName, barberShopName, barberPhotoUrl, barberSpecialties, predictedScore, recommenderCount
   - `TasteEntry`: specialty, avgScore, count

### Verification
```
- [ ] taste_similarity returns null for <3 shared ratings, valid correlation for 3+
- [ ] recommended_barbers returns barbers the user hasn't rated, sorted by predicted score
- [ ] taste_profile returns specialty breakdown with avg scores
- [ ] taste_match returns 0-100 percentage
- [ ] All functions have set search_path = ''
- [ ] Swift DTOs decode correctly from RPC responses
```

### Performance Note
`recommended_barbers` calls `taste_similarity` once per candidate user — O(N) where N = users with 3+ shared ratings. Acceptable for <10K users. At scale, precompute similarity into a `user_similarities` materialized view refreshed on a schedule.

### Exit Criteria
Recommendation RPC functions deployed and callable from Swift. Predictions require 3+ shared barber ratings between users (returns empty otherwise).

---

## Step 4: Taste Profile — Live Data in Profile View

**Depends on**: Steps 2, 3

### Context Brief
- `ProfileView.swift` shows hardcoded taste bars: `tasteTag("Fades", progress: 0.9)`
- New `taste_profile` RPC returns real specialty preferences
- New `taste_match` RPC returns match % for friend profiles

### Tasks

1. **Update `ProfileViewModel`** (created in Step 2):
   - Add `fetchTasteProfile()` calling `SupabaseService.fetchTasteProfile(userId:)`
   - Store as `tasteEntries: [TasteEntry]`
   - Calculate progress bars: `entry.avgScore / 10.0`

2. **Update `ProfileView.swift`**:
   - Replace hardcoded taste tags with real data from ViewModel
   - Show top 5 specialties with progress bars based on `avgScore`
   - Empty state: "Rate 3+ barbers to see your taste profile"

3. **Add taste match to user profiles**:
   - When viewing another user's profile, call `fetchTasteMatch(userA:userB:)`
   - Display as colored percentage badge (green >70%, yellow 40-70%, red <40%)

### Verification
```
- [ ] Taste profile shows real specialty preferences from user's ratings
- [ ] Progress bars reflect actual avg scores (not hardcoded)
- [ ] Match percentage appears on other users' profiles
- [ ] Empty state shown when insufficient ratings
```

### Exit Criteria
Profile's taste section driven by real rating data. Match percentage visible on friend profiles.

---

## Step 5: Recommendation UI — Home Screen & Discover

**Depends on**: Steps 2a, 3

### Context Brief
- `recommended_barbers` RPC returns predicted scores for unrated barbers
- Home screen needs "Recommended for you" section
- Search/Discover needs "Based on your taste" section

### Tasks

1. **Create `RecommendationViewModel`**:
   - Fetch recommendations from `SupabaseService.fetchRecommendations(userId:)`
   - Track loading/error states
   - Minimum gate: don't call RPC if user has rated <5 barbers

2. **Add to `HomeView.swift`**:
   - New section between quick actions and feed: "Recommended for You"
   - Horizontal ScrollView of `BarberCardCompact` showing predicted score
   - "Based on your taste" subtitle
   - Hide section if no recommendations available

3. **Add to `SearchView.swift`**:
   - New section: "Recommended" above trending
   - Show predicted score in yellow badge on each card
   - "We think you'll rate this X.X" label

4. **Create `RecommendedBarberCard` component**:
   - Barber photo, name, shop
   - Predicted score badge with "Predicted" label
   - "Based on X similar users" subtitle

### Verification
```
- [ ] Recommendations appear on Home after rating 5+ barbers
- [ ] Predicted scores displayed as yellow badges
- [ ] "Recommended" section hidden when <5 ratings or no recommendations
- [ ] Tapping a recommended barber navigates to BarberDetailView
```

### Exit Criteria
Users see personalized barber recommendations on Home and Discover tabs after rating 5+ barbers.

---

## Step 6: Push Notifications — Supabase Backend (parallel with Step 7)

**Why**: Notify users when friends rate barbers, new barbers added nearby, etc.

### Context Brief
- Supabase Edge Functions for server-side push logic
- APNs (Apple Push Notification service) for iOS delivery
- Need: device token storage, notification triggers, Edge Function

### Tasks

1. **Create migration: `create_push_tables`**:
   ```sql
   create table public.device_tokens (
     id uuid primary key default gen_random_uuid(),
     user_id uuid references public.profiles(id) on delete cascade not null,
     token text not null,
     platform text default 'ios' check (platform in ('ios', 'android')),
     created_at timestamptz default now(),
     unique(user_id, token)
   );

   alter table public.device_tokens enable row level security;

   create policy "Users can manage their own tokens"
     on public.device_tokens for all
     using ((select auth.uid()) = user_id)
     with check ((select auth.uid()) = user_id);
   ```

2. **Deploy Edge Function: `send-push`** (Deno/TypeScript):
   - Accepts: `{ user_ids: string[], title: string, body: string, data?: object }`
   - Looks up device tokens for each user from `device_tokens` table
   - Sends APNs request via HTTP/2 using `@apple/app-store-server-api` or raw `fetch` with JWT
   - **APNs auth**: Use token-based auth (p8 key). Store as Supabase secrets:
     - `APNS_KEY_ID` — from Apple Developer portal
     - `APNS_TEAM_ID` — Apple team ID
     - `APNS_PRIVATE_KEY` — p8 key contents (base64 encoded)
     - `APNS_BUNDLE_ID` — `com.bhh.app` (or actual bundle ID)
   - APNs endpoint: `https://api.push.apple.com/3/device/{token}` (production) or `api.sandbox.push.apple.com` (development)
   - Sign JWT with ES256 algorithm using the p8 key, kid=KEY_ID, iss=TEAM_ID

3. **Deploy Edge Function: `on-rating-created`** (webhook trigger):
   - Triggered by INSERT on `ratings` table (via Supabase Database Webhook)
   - Finds followers of the rating user
   - Calls `send-push` with "X rated a new barber: Y"

4. **Create Database Webhook**:
   - Table: `ratings`, Event: `INSERT`
   - Target: Edge Function `on-rating-created`

### Verification
```
- [ ] device_tokens table created with RLS
- [ ] send-push Edge Function deploys and accepts test payload
- [ ] on-rating-created triggers when a rating is inserted
- [ ] Followers receive push notification content (test with curl)
```

### Exit Criteria
Backend push infrastructure ready: device token storage, send function, and automatic trigger on new ratings.

---

## Step 7: Push Notifications — iOS Client (parallel with Step 6)

**Why**: Register for push, store device token, display notifications.

### Context Brief
- Need `UNUserNotificationCenter` registration
- Store APNs token to Supabase `device_tokens` table
- Handle notification tap to navigate to relevant screen

### Tasks

1. **Create `PushNotificationService.swift`**:
   - Request notification permission (`UNUserNotificationCenter.requestAuthorization(options: [.alert, .badge, .sound])`)
   - Register for remote notifications (`UIApplication.shared.registerForRemoteNotifications`)
   - Implement `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)` in AppDelegate or via `UIApplicationDelegateAdaptor`
   - Convert Data token to hex string: `token.map { String(format: "%02x", $0) }.joined()`
   - Save token to `SupabaseService.registerDeviceToken(userId:token:)`

2. **Create `SupabaseService+Push.swift`** (new extension file — avoids conflicts):
   - `registerDeviceToken(userId:token:)` — UPSERT to `device_tokens` (handles re-registration)
   - `removeDeviceToken(userId:token:)` — DELETE from `device_tokens`

3. **Create `NotificationHandler.swift`**:
   - Conform to `UNUserNotificationCenterDelegate`
   - Parse notification payload `data` field
   - Navigate to barber detail or user profile based on payload type
   - Handle foreground notification display

4. **Wire into `BHHApp.swift`**:
   - Initialize `PushNotificationService` on app launch
   - Set `UNUserNotificationCenter.delegate`
   - Call `requestPermission()` after onboarding

### Verification
```
- [ ] App requests push permission on first launch
- [ ] Device token saved to Supabase device_tokens table
- [ ] Notification tap navigates to correct screen
- [ ] Token removed on logout
```

### Exit Criteria
iOS app registers for push, stores token in Supabase, and handles incoming notifications with deep navigation.

---

## Invariants (verify after every step)

1. All existing `#Preview` macros still render correctly
2. No `Barber.samples` references in View files (only in Model files for previews)
3. All Supabase functions have `set search_path = ''`
4. All RLS policies use `(select auth.uid())` pattern
5. No Supabase keys in git-committed source (use xcconfig)
6. App still launches with 5 working tabs

## Rollback Strategy

Each step is independently revertable:
- **DB migrations**: Each migration is a separate Supabase migration (can be reverted)
- **Swift changes**: Each step modifies distinct files with minimal overlap
- **Edge Functions**: Can be deleted without affecting other functionality
- **Recommendation engine**: Returns empty array when insufficient data — safe to deploy with no users

## Model Tier Assignment

| Step | Tier | Rationale |
|------|------|-----------|
| 1 | Default | Wiring existing code, low risk |
| 2 | Default | Repetitive view binding |
| 3 | Strongest | Complex SQL (Pearson correlation, weighted predictions) |
| 4 | Default | View updates with new data source |
| 5 | Default | UI composition with existing components |
| 6 | Strongest | Edge Functions + APNs integration + webhooks |
| 7 | Default | Standard iOS push notification boilerplate |
