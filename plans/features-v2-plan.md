# BHH Features V2 — Implementation Plan

> Created: 2026-04-05
> Scope: Barber photos, barber signups, following list, autodiscover search filters, bug fixes

---

## Phase 0: Bug Fix — Remove Hamburger Menu Icon

**Problem:** HomeView has a non-functional `line.3.horizontal` (hamburger) icon in the top-left toolbar that does nothing.

**File:** `BHH/Views/Home/HomeView.swift:33-38`

### Tasks

1. **Remove the toolbar item** containing `Image(systemName: "line.3.horizontal")` from HomeView's `.toolbar` modifier
2. **Add "BHH" title** or keep the navigation bar clean (inline title display mode is already set)

### Verification
- Build succeeds
- HomeView no longer shows the three-line icon in the top-left
- No tap target that does nothing

---

## Phase 1: Barber Photo Gallery

**Goal:** Allow users to upload and view multiple photos for each barber (haircut results, shop photos, etc.)

### Current State
- Barbers have a single `photo_url` field (text, avatar-only)
- Ratings table has a `photos text[]` column already in schema but not wired to UI
- Supabase Storage already configured — `uploadAvatar` method in SupabaseService shows the pattern (PUT to `storage/v1/object/`, with `x-upsert` header)
- `PhotosPicker` already used in `EditProfileView.swift` — reusable pattern

### Tasks

#### 1a. Database: Create `barber_photos` table
```sql
create table barber_photos (
  id uuid primary key default gen_random_uuid(),
  barber_id uuid references barbers(id) not null,
  user_id uuid references profiles(id) not null,
  photo_url text not null,
  caption text,
  created_at timestamptz default now()
);

-- RLS: anyone can view, only uploader can insert/delete
alter table barber_photos enable row level security;
create policy "Photos are viewable by everyone" on barber_photos for select using (true);
create policy "Users can upload photos" on barber_photos for insert with check (auth.uid() = user_id);
create policy "Users can delete own photos" on barber_photos for delete using (auth.uid() = user_id);

-- Create storage bucket
-- In Supabase Dashboard: create "barber-photos" bucket, public access
```

#### 1b. SupabaseService: Add photo upload/fetch methods
- `uploadBarberPhoto(barberId: String, imageData: Data) async throws -> String` — upload to `barber-photos/{barber_id}/{uuid}.jpg`, insert row into `barber_photos`, return public URL
- `fetchBarberPhotos(barberId: String) async throws -> [BarberPhoto]` — query `barber_photos` table filtered by `barber_id`, ordered by `created_at desc`
- `deleteBarberPhoto(id: String) async throws` — delete from storage + table

**Pattern to follow:** `uploadAvatar()` in `SupabaseService.swift:531-549` — same storage upload pattern with upsert header

#### 1c. Model: `BarberPhoto`
```swift
struct BarberPhoto: Identifiable, Codable {
    let id: String
    let barberId: String
    let userId: String
    let photoUrl: String
    let caption: String?
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id, barberId = "barber_id", userId = "user_id"
        case photoUrl = "photo_url", caption, createdAt = "created_at"
    }
}
```

#### 1d. UI: Photo gallery in BarberDetailView
- Add horizontal photo gallery section between hero and dual scores in `BarberDetailView`
- `ScrollView(.horizontal)` with `AsyncImage` thumbnails (120x120, rounded corners)
- Tap to open full-screen photo viewer (sheet with `TabView` for swiping)
- "Add Photo" button (camera.plus icon) at end of scroll — opens `PhotosPicker`
- Use same compress-to-JPEG pattern from `EditProfileView.swift:115-137`

#### 1e. UI: Photos in rating flow
- Wire the existing `photos text[]` column on ratings — after the review text step, add optional photo attachment
- Show rating photos in review cards on BarberDetailView

### Verification
- Can upload a photo from BarberDetailView → appears in gallery
- Photos persist across app restarts
- Photo gallery scrolls horizontally with thumbnails
- Full-screen viewer works with swipe
- Photos in rating flow attach to the rating

### Anti-patterns
- Do NOT load full-resolution images in thumbnails — use smaller size or Supabase image transforms
- Do NOT allow unlimited uploads — cap at ~10 photos per barber per user

---

## Phase 2: Barber Signup / Claim Flow

**Goal:** Let barbers create accounts and claim/manage their profiles.

### Current State
- Auth is email/password only via `AuthView.swift` — single flow for all users
- `profiles` table has `id, username, display_name, avatar_url, bio`
- No concept of "barber user" vs "regular user"
- Barbers table is separate from profiles — barbers are seeded data, not user accounts

### Tasks

#### 2a. Database: Add barber-user link
```sql
-- Add owner column to barbers table
alter table barbers add column owner_id uuid references profiles(id);

-- Add role to profiles  
alter table profiles add column role text default 'user' check (role in ('user', 'barber'));

-- RLS: barber owners can update their own barber row
create policy "Barber owners can update" on barbers for update using (auth.uid() = owner_id);
```

#### 2b. SupabaseService: Barber signup methods
- `signUpAsBarber(email:, password:, barberName:, shopName:, ...)` — creates auth user, profile with role='barber', and barber row linked via `owner_id`
- `claimBarberProfile(barberId: String)` — link existing barber row to current user (for barbers already in the system)
- `updateBarberProfile(...)` — update barber fields (bio, phone, instagram, specialties, address)

#### 2c. UI: Barber signup option on AuthView
- Add "I'm a barber" toggle or separate tab on the auth screen
- When toggled: show additional fields — barber name, shop name, address, phone, specialties picker
- After signup: navigate to barber profile setup screen (photo upload, bio, etc.)

#### 2d. UI: Barber dashboard (optional scope extension)
- Simple view for barber users to see their stats, reviews, and manage their profile
- Accessible from Profile tab when `role == 'barber'`

### Verification
- Can sign up as a barber with extra fields
- Barber row created in database with `owner_id` set
- Barber can edit their own profile (name, bio, photos, specialties)
- Regular users cannot edit barber profiles
- Existing barber profiles can be "claimed"

### Anti-patterns
- Do NOT create a completely separate app flow — barbers should still be able to rate other barbers
- Do NOT skip email verification for barber accounts

---

## Phase 3: Following List View

**Goal:** Dedicated view showing all barbers the user follows, accessible from the Profile tab.

### Current State
- `barber_follows` table exists with `user_id, barber_id, created_at`
- `followBarber()`, `unfollowBarber()`, `isFollowing()` all work in SupabaseService
- ProfileView shows follower/following counts but no way to see the list
- No view to see who you follow

### Tasks

#### 3a. SupabaseService: Fetch followed barbers
- `fetchFollowedBarbers() async throws -> [Barber]` — query `barber_follows` joined with `barbers` for current user, return full Barber objects with stats

#### 3b. UI: FollowingListView
- New view: `BHH/Views/Profile/FollowingListView.swift`
- List of followed barbers using existing `BarberRowView` component from SearchView
- Each row shows barber avatar, name, shop, distance, score
- Swipe-to-unfollow action
- Empty state: "You're not following any barbers yet"

#### 3c. Navigation: Wire into Profile
- Make the "Following" stat in ProfileView tappable → `NavigationLink` to `FollowingListView`
- Add `.barberNavigationDestination()` so tapping a barber row navigates to detail

### Verification
- Tapping "Following" count on Profile navigates to the following list
- All followed barbers appear with correct data
- Swipe to unfollow works and updates the list
- Tapping a barber navigates to BarberDetailView
- Following count updates after unfollowing

### Anti-patterns
- Do NOT duplicate the barber row UI — reuse `BarberRowView` from SearchView
- Do NOT fetch follows without joining barber data (avoid N+1 queries)

---

## Phase 4: Autodiscover / Search Filters

**Goal:** Enhanced search with auto-discovery filters — filter by distance, rating, specialty, price range, etc. Similar to modern booking app filter sheets.

### Current State
- SearchView has horizontal specialty filter chips (All, Fades, Lineups, Beards, etc.)
- `.searchable` text search on barber name/shop
- SearchViewModel filters barbers by specialty and search text
- No distance filter, no rating filter, no sort options

### Tasks

#### 4a. Model: SearchFilters
```swift
struct SearchFilters {
    var maxDistance: Double? // miles
    var minRating: Double?  // 0-10
    var specialties: Set<String>
    var sortBy: SortOption // .distance, .rating, .newest
}
```

#### 4b. UI: Filter sheet
- Filter icon button in SearchView toolbar → presents a sheet
- **Distance slider** — 1mi to 25mi (or "Any")
- **Minimum rating** — 0 to 10 with step 0.5
- **Specialties** — multi-select chips (reuse existing pill style)
- **Sort by** — segmented: Distance / Rating / Newest
- "Apply" button at bottom, "Reset" to clear
- Active filter count badge on the filter icon

#### 4c. SearchViewModel: Apply filters
- Update `filteredBarbers` computed property to respect all filter criteria
- Distance filtering requires user location — already available via `LocationService.shared`
- Sort by distance (using `distanceMiles`), rating (using `avgScore`), or newest (`createdAt`)

#### 4d. UI: "Discover" auto-suggestions
- Below the search bar, show contextual suggestions based on location/history:
  - "Near You" — barbers within 2mi
  - "Highly Rated" — barbers with avg score > 8.0
  - "New in Town" — barbers added in last 30 days
- Tapping a suggestion applies the corresponding filter

### Verification
- Filter sheet opens and all controls work
- Distance filter correctly limits results
- Rating filter works
- Multi-specialty selection works
- Sort order changes results
- Active filter badge shows count
- Auto-suggestions apply correct filters

### Anti-patterns
- Do NOT filter client-side for distance if the dataset grows — use the existing `nearby_barbers` RPC for distance queries
- Do NOT make the filter sheet overly complex — keep it clean and fast

---

## Phase 5: UI Refresh (Optional)

**Goal:** UI improvements based on user feedback. Scope TBD — depends on the reference photo sent.

### Possible Changes
- Updated card styles
- New color scheme or accent colors
- Different layout for home feed
- Updated typography or spacing

### Note
This phase is marked optional pending the specific UI direction from the reference photo. Can be scoped once the direction is confirmed.

---

## Execution Order

| Phase | Effort | Dependencies |
|-------|--------|-------------|
| 0: Bug fix (hamburger icon) | ~5 min | None |
| 1: Barber photos | Medium | Supabase storage bucket |
| 2: Barber signups | Medium-Large | DB migration |
| 3: Following list | Small | None (existing data) |
| 4: Search filters | Medium | None |
| 5: UI refresh | TBD | Design direction |

**Recommended order:** Phase 0 → 3 → 4 → 1 → 2 → 5

Rationale: Start with the quick bug fix and low-effort high-value features (following list, search filters), then tackle the larger photo and signup features that need DB/storage changes.
