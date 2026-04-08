# BHH - "Beli for Barbers" iOS App Plan

> A personalized barber discovery and rating app using Beli's Elo-based pairwise comparison system, adapted for the barbershop industry. Styled after a premium delivery-tracking UI: monochrome + golden yellow accent, card-based, minimalist.

---

## Design System (extracted from reference image)

| Token | Value | Usage |
|---|---|---|
| **Primary BG** | `#FFFFFF` | Screen backgrounds |
| **Secondary BG** | `#F5F5F5` | Card backgrounds, section dividers |
| **Accent** | `#F5C518` (golden yellow) | Status badges, highlights, CTAs, active states |
| **Text Primary** | `#1A1A1A` | Headings, primary labels |
| **Text Secondary** | `#8E8E93` | Metadata, timestamps, captions |
| **Border** | `#E5E5EA` | Card borders, dividers |
| **Corner Radius** | 16pt (cards), 24pt (badges/pills), 50% (avatars) | Rounded everything |
| **Shadows** | `0 2 8 rgba(0,0,0,0.08)` | Subtle card elevation |
| **Typography** | SF Pro Display (bold/heavy for headings), SF Pro Text (regular for body) | iOS system fonts |
| **Tab Bar** | 5 tabs with SF Symbol icons, yellow tint for active | Bottom navigation |
| **Status Badges** | Yellow-filled pill = active, outlined pill = completed | Status indicators |
| **Avatars** | 40-48pt circular with border | Barber/user photos |
| **Action Buttons** | 48pt circular with icon, light gray bg | Message, call, share |
| **Timeline** | Vertical line with filled/unfilled circles, bold step labels | Appointment tracking |
| **Map Overlay** | Card at bottom of full-screen map with drag indicator | Barber detail on map |

---

## Tech Stack

| Layer | Technology |
|---|---|
| UI | SwiftUI (iOS 17+) |
| Architecture | MVVM + `@Observable` macro |
| Navigation | `NavigationStack` + `TabView` |
| Local Storage | SwiftData |
| Backend | Supabase (PostgreSQL + PostGIS + Auth + Realtime) |
| Auth | Supabase Auth + Sign in with Apple |
| Maps | SwiftUI `Map` (iOS 17+ API) + CoreLocation |
| Images | AsyncImage + Nuke for caching |
| Push | APNs via Supabase Edge Functions |

---

## Phase 1: Project Scaffolding & Design System

**Goal**: Xcode project with tab navigation, design tokens, and reusable components.

### Tasks

1. **Create Xcode project** named `BHH` with SwiftUI lifecycle, target iOS 17+
2. **Set up folder structure**:
   ```
   BHH/
   ├── App/BHHApp.swift
   ├── Design/
   │   ├── Theme.swift          (colors, fonts, spacing constants)
   │   └── Components/
   │       ├── BHHCard.swift     (rounded card with shadow)
   │       ├── StatusBadge.swift (yellow pill / outlined pill)
   │       ├── AvatarView.swift  (circular image with border)
   │       ├── ActionButton.swift(circular icon button)
   │       └── TimelineView.swift(vertical dot timeline)
   ├── Models/
   ├── ViewModels/
   ├── Views/
   │   ├── Home/
   │   ├── Search/
   │   ├── Map/
   │   ├── Rating/
   │   └── Profile/
   ├── Services/
   └── Navigation/
   ```
3. **Implement `Theme.swift`** with all design tokens from the table above
4. **Build reusable components**: `BHHCard`, `StatusBadge`, `AvatarView`, `ActionButton`
5. **Set up `TabView`** with 5 tabs: Home, Search, Map, Rate, Profile - each with its own `NavigationStack`, yellow active tint
6. **Create `Router.swift`** with `NavigationPath` and `AppDestination` enum

### Verification
- App launches with 5-tab navigation
- Each tab shows a placeholder view with the correct title
- Yellow accent color visible on active tab
- Cards, badges, avatars render correctly in a preview

### Anti-patterns to avoid
- Do NOT use `NavigationView` (deprecated)
- Do NOT wrap `TabView` inside a `NavigationStack`
- Do NOT use `ObservableObject`/`@Published` - use `@Observable`

---

## Phase 2: Data Models & Supabase Backend

**Goal**: Supabase project with schema, auth, and Swift models synced.

### Tasks

1. **Create Supabase project** for BHH
2. **Design database schema**:
   ```sql
   -- Users
   create table profiles (
     id uuid references auth.users primary key,
     username text unique not null,
     display_name text,
     avatar_url text,
     bio text,
     created_at timestamptz default now()
   );

   -- Barbers
   create table barbers (
     id uuid primary key default gen_random_uuid(),
     name text not null,
     shop_name text,
     bio text,
     photo_url text,
     location geography(POINT, 4326),
     address text,
     city text,
     phone text,
     instagram text,
     specialties text[],  -- e.g. ['fades', 'lineups', 'beard']
     created_at timestamptz default now()
   );

   -- Ratings (Elo-based, stores final computed score)
   create table ratings (
     id uuid primary key default gen_random_uuid(),
     user_id uuid references profiles(id) not null,
     barber_id uuid references barbers(id) not null,
     score numeric(4,2),  -- 0.00-10.00 (Elo-derived)
     sentiment text check (sentiment in ('liked', 'fine', 'disliked')),
     review text,
     tags text[],  -- e.g. ['great fade', 'clean shop', 'long wait']
     photos text[],
     created_at timestamptz default now(),
     unique(user_id, barber_id)
   );

   -- Pairwise comparisons (for Elo calculation)
   create table comparisons (
     id uuid primary key default gen_random_uuid(),
     user_id uuid references profiles(id) not null,
     winner_barber_id uuid references barbers(id) not null,
     loser_barber_id uuid references barbers(id) not null,
     created_at timestamptz default now()
   );

   -- Social follows
   create table follows (
     follower_id uuid references profiles(id),
     following_id uuid references profiles(id),
     created_at timestamptz default now(),
     primary key (follower_id, following_id)
   );

   -- Want to try (wishlist)
   create table wishlists (
     user_id uuid references profiles(id),
     barber_id uuid references barbers(id),
     created_at timestamptz default now(),
     primary key (user_id, barber_id)
   );
   ```
3. **Enable PostGIS** extension for geospatial queries
4. **Create RPC function** `nearby_barbers(lat, lng, radius_miles)` using PostGIS
5. **Create Swift models** matching the schema using `Codable` (for Supabase) and `@Model` (for SwiftData local cache)
6. **Set up `SupabaseService.swift`** with client init, auth methods, and CRUD operations
7. **Implement Sign in with Apple** flow

### Verification
- Can create a user account via Sign in with Apple
- Can insert and query barbers from Supabase
- `nearby_barbers` RPC returns barbers within a given radius
- Swift models decode correctly from Supabase responses

### Anti-patterns to avoid
- Do NOT store Supabase keys in source code - use `.xcconfig` or environment variables
- Do NOT skip Row Level Security (RLS) policies on Supabase tables

---

## Phase 3: Home Feed & Social Features

**Goal**: Home screen showing friends' recent ratings in a scrollable feed, styled per the reference design.

### Tasks

1. **Build `HomeView`**:
   - Header with user greeting and avatar (top-left), notification bell (top-right)
   - Search bar at top (`.searchable` modifier)
   - "Nearest barber" highlight card (yellow background, like "Nearest delivery" in reference)
   - Horizontal quick-action row: icons for "Top Rated", "Nearby", "New", "Trending" in circular buttons
   - "Recent Activity" section - friends' latest ratings as `BHHCard` items
2. **Build `FeedCardView`**:
   - Friend's avatar + name + timestamp
   - Barber name + shop name
   - Score badge (yellow pill showing their Elo score)
   - Review snippet + photos if any
   - Like/comment actions
3. **Build `HomeViewModel`** with `@Observable`:
   - Fetch current user's feed from Supabase (ratings from followed users, ordered by date)
   - Fetch nearest barber based on location
4. **Implement follow/unfollow** functionality
5. **Add pull-to-refresh** on the feed

### Verification
- Home screen matches reference style: yellow accent card at top, clean white cards below
- Feed loads friends' ratings with avatars, scores, and timestamps
- Pull-to-refresh works
- Quick action buttons navigate to filtered views

### Anti-patterns to avoid
- Do NOT load all ratings at once - use Supabase pagination (`.range()`)
- Do NOT block the main thread - use `.task { }` for async data fetching

---

## Phase 4: Barber Detail & Map View

**Goal**: Barber profile page with ratings/reviews and a map view showing nearby barbers with routes.

### Tasks

1. **Build `BarberDetailView`** (modeled after the package detail + live tracking screens):
   - Large header: barber name, shop name, status badge
   - Barber photo (circular avatar, large)
   - Stats row: average score, total ratings, specialties
   - "Your predicted score" + "Friends' average" (dual-score like Beli)
   - Specialties tags (pill badges)
   - Reviews section: timeline-style list of ratings with avatars
   - Action buttons at bottom: Message, Call, Share (circular buttons like reference)
   - "Rate this barber" CTA button (yellow, full-width)
   - "Want to try" bookmark button
2. **Build `BarberMapView`** (modeled after the live tracking map screen):
   - Full-screen `Map(position:)` with `UserAnnotation()`
   - Custom `Annotation` pins for barbers (yellow pin style)
   - Route polyline from user to selected barber
   - Bottom card overlay (`.presentationDetents([.fraction(0.3), .medium, .large])`) showing selected barber info:
     - Barber name, shop, distance
     - Score badge
     - Quick actions (call, directions)
   - "Live tracking" label in top-right (for map header style)
3. **Build `MapViewModel`** with `@Observable`:
   - Fetch nearby barbers using `nearby_barbers` RPC
   - Calculate route using `MKDirections`
   - Manage map camera position
4. **Implement `LocationService`** using CoreLocation with `CLLocationUpdate` async stream

### Verification
- Barber detail shows all info in the reference card style
- Map shows user location + barber pins
- Tapping a pin shows the bottom card with barber info
- Route line draws from user to selected barber
- Yellow pins match the accent color

### Anti-patterns to avoid
- Do NOT use deprecated `Map(coordinateRegion:)` - use iOS 17 `Map(position:)` API
- Do NOT request "Always" location permission - use "When In Use"

---

## Phase 5: Elo Rating System & Pairwise Comparisons

**Goal**: Core rating flow using Beli-style pairwise comparisons to generate Elo scores.

### Tasks

1. **Build the rating flow** (3-step sheet):
   - **Step 1 - Sentiment**: Three large buttons: "Loved it!" (green), "It was okay" (yellow), "Not great" (red) - styled as cards
   - **Step 2 - Pairwise Comparisons**: Show two barber cards side-by-side, ask "Who gave the better cut?" Repeat 3-5 times to place the new barber in the user's ranked list
   - **Step 3 - Details**: Optional review text, tags (multi-select pills: "Great fade", "Clean shop", "Friendly", "Quick", "Good price", etc.), photo upload
2. **Implement Elo algorithm** in `RatingEngine.swift`:
   ```
   - Each barber starts with Elo 1500 (per user)
   - K-factor = 32
   - After comparisons, convert Elo ratings to 0-10 scale:
     score = 10 * (barberElo - minElo) / (maxElo - minElo)
   - Top barber always = 10.0
   ```
3. **Build `RatingViewModel`**:
   - Select comparison opponents intelligently (barbers rated similarly, same specialty preferred)
   - Calculate new Elo scores after each comparison
   - Save final rating + all comparisons to Supabase
   - Update local ranked list
4. **Build `RankedListView`** - user's personal barber rankings:
   - Numbered list sorted by Elo score
   - Each row: rank number, barber avatar, name, score (yellow badge)
   - Swipe to re-compare or delete rating
5. **Implement "Want to Try" wishlist** with bookmark icon toggle

### Verification
- Rating flow presents sentiment -> comparisons -> details
- Elo scores recalculate correctly after each comparison
- Ranked list updates in real-time after rating
- Scores are on 0-10 scale with top barber at 10.0
- Comparisons are stored for algorithm refinement

### Anti-patterns to avoid
- Do NOT use absolute scores (1-10 picker) - the whole point is pairwise comparison
- Do NOT compare barbers from wildly different specialties if avoidable
- Do NOT allow rating without at least the sentiment step

---

## Phase 6: Personalized Recommendations & Taste Profile

**Goal**: Collaborative filtering recommendations and visible taste profile.

### Tasks

1. **Build recommendation engine** (Supabase Edge Function or PostgreSQL function):
   - Find users with similar Elo rankings (cosine similarity on shared barber ratings)
   - Predict scores for unrated barbers based on similar users' ratings
   - Return top-N recommended barbers for a user
2. **Build `RecommendationsView`**:
   - "Recommended for you" section on Home with horizontal scroll of barber cards
   - Each card shows: barber photo, name, predicted score (yellow badge), distance
   - "Based on your taste" subtitle
3. **Build `TasteProfileView`** (accessible from Profile tab):
   - Visual breakdown of user's preferences: preferred specialties, price range, distance preferences
   - Derived from rating patterns (e.g., "You tend to prefer barbers who specialize in fades")
   - Match percentage with friends (color-coded: green = high match, yellow = medium, red = low)
4. **Build `DiscoverView`** in Search tab:
   - Trending barbers in your city
   - "Friends' favorites" - barbers highly rated by people you follow
   - Filter by: specialty, distance, price range
   - Leaderboard: top-rated barbers in your area
5. **Implement taste match score** between users:
   - Compare overlapping barber ratings using Pearson correlation
   - Display as percentage on friend profiles

### Verification
- Recommendations appear on home screen after rating 5+ barbers
- Predicted scores are reasonable (not random)
- Taste profile reflects actual rating patterns
- Match percentages appear on friend profiles
- Discover view shows relevant barbers with filters

### Anti-patterns to avoid
- Do NOT show recommendations until user has rated enough barbers (minimum 5)
- Do NOT expose raw algorithm details - keep it as "predicted score"

---

## Phase 7: Profile, Social & Polish

**Goal**: Complete profile screen, social features, and UI polish.

### Tasks

1. **Build `ProfileView`**:
   - User avatar (large, circular), display name, username, bio
   - Stats row: barbers rated, following, followers
   - Taste Profile summary card
   - Two segment tabs: "Rated" (ranked list) and "Want to Try" (wishlist)
   - Settings gear icon in nav bar
2. **Build `UserProfileView`** (viewing another user):
   - Same layout as own profile
   - Taste match percentage badge (yellow pill)
   - Follow/unfollow button
   - Their ranked list (public)
3. **Build `LeaderboardView`**:
   - City-based rankings: most barbers rated
   - Each row: rank, avatar, username, count, match percentage
4. **Implement push notifications** (via Supabase + APNs):
   - "Your friend rated a new barber"
   - "New barber added near you"
   - Appointment reminders
5. **UI Polish pass**:
   - Smooth transitions and animations (`.matchedGeometryEffect` for shared elements)
   - Haptic feedback on rating comparisons
   - Skeleton loading states (shimmer effect matching card shapes)
   - Empty states with illustrations
   - Error states with retry buttons
6. **Dark mode support** - invert backgrounds, keep yellow accent

### Verification
- Profile shows all user data correctly
- Can view other users' profiles with match percentage
- Leaderboard ranks users correctly
- Push notifications arrive
- App looks polished with smooth animations
- Dark mode works throughout

### Anti-patterns to avoid
- Do NOT skip empty/error states - they are critical for UX
- Do NOT hardcode strings - use `LocalizedStringKey` for future localization

---

## Phase 8: Testing & App Store Prep

**Goal**: Test coverage, performance, and App Store submission readiness.

### Tasks

1. **Unit tests**: Elo algorithm, rating calculations, model encoding/decoding
2. **UI tests**: Rating flow end-to-end, navigation between tabs, search
3. **Performance**: Profile with Instruments - check for memory leaks, slow renders
4. **App Store assets**: App icon (minimalist scissors/barber pole in yellow on white), screenshots, description
5. **Privacy**: App Tracking Transparency if needed, privacy policy, data deletion support
6. **TestFlight beta** distribution

### Verification
- All unit tests pass
- UI tests complete the rating flow successfully
- No memory leaks in Instruments
- App Store Connect shows all required metadata complete

---

## Execution Order

Execute phases **sequentially**. Each phase builds on the previous. Within each phase, tasks can be parallelized where independent.

| Phase | Depends On | Core Deliverable |
|---|---|---|
| 1 | Nothing | Navigable app shell with design system |
| 2 | Phase 1 | Backend + data models + auth |
| 3 | Phase 2 | Home feed with social activity |
| 4 | Phase 2 | Barber detail + map |
| 5 | Phase 4 | Rating system (core feature) |
| 6 | Phase 5 | Recommendations engine |
| 7 | Phase 6 | Profile, social, polish |
| 8 | Phase 7 | Testing + App Store |

Phases 3 and 4 can run **in parallel** after Phase 2 is  complete.
