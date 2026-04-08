# Plan: Qualitative → Quantitative Rating System

> **Goal**: Replace the indirect Elo-derived scoring (sentiment buttons + pairwise comparisons) with a direct numeric score input (0.0–10.0) while preserving tags, reviews, and the existing ranked list display.

---

## Current System (Qualitative)

| Step | UI | How score is produced |
|------|----|-----------------------|
| 1. Sentiment | 3 buttons: "Loved it!", "It was okay", "Not great" | Sets initial Elo offset (+100 / 0 / -100) |
| 2. Pairwise | Side-by-side barber cards × up to 4 rounds | Elo wins/losses refine placement |
| 3. Details | Tag pills + review text | No score impact |
| **Result** | Score 0.00–10.00 written to `ratings.score` | Elo normalized to 0–10 scale |

**Files touched by current flow:**
- `BHH/Views/Rating/RatingFlowView.swift` — 3-step sheet UI (sentiment → comparison → details)
- `BHH/Views/Rating/RateTabView.swift` — barber list + "Your Rankings" display
- `BHH/ViewModels/RatingViewModel.swift` — flow state, Elo engine calls, submission
- `BHH/Services/RatingEngine.swift` — Elo algorithm, opponent selection, normalization
- `BHH/Models/Rating.swift` — `Rating` struct with `Sentiment` enum, `Comparison` struct, `BarberTag` enum
- `BHH/Services/SupabaseService.swift:334` — `submitRatingWithComparisons()` RPC call
- Supabase RPC: `submit_rating_with_comparisons` — inserts rating + comparison rows

---

## Target System (Quantitative)

| Step | UI | How score is produced |
|------|----|-----------------------|
| 1. Score | Slider 0.0–10.0 (0.5 increments) with large number display | **User directly inputs score** |
| 2. Details | Tag pills + review text (unchanged) | No score impact |
| **Result** | Score 0.00–10.00 written to `ratings.score` | Direct from user input |

**Key decisions:**
- Remove sentiment step and pairwise comparison step entirely
- Keep `sentiment` column in DB — derive it from score (≥7 = liked, 4–6.9 = fine, <4 = disliked) for backward compat
- Keep `comparisons` table but stop writing to it (no migration needed)
- RatingEngine.swift becomes unused — delete or leave as dead code (recommend delete)
- Existing scores in DB remain valid (they're already 0–10 numeric)

---

## Phase 1: Score Input UI

**What to implement:**
Replace the 3-step `RatingFlowView` with a 2-step flow: Score → Details.

**File: `BHH/Views/Rating/RatingFlowView.swift`**

1. Change `RatingStep` enum: remove `.sentiment` and `.comparison`, add `.score`
   ```swift
   enum RatingStep {
       case score    // NEW: direct numeric input
       case details  // existing, unchanged
   }
   ```

2. Replace `sentimentStep` computed property with `scoreStep`:
   - Large barber avatar + name (keep existing layout)
   - Prompt: "How was your cut with {name}?"
   - Large centered score display (e.g., `Text("7.5")` in `.system(size: 72, weight: .bold)`)
   - Horizontal `Slider(value:in:step:)` from 0 to 10, step 0.5
   - Score label hints: "0 = terrible" left, "10 = perfect" right
   - "Next" button (accent color, full-width) to advance to `.details`

3. Remove `comparisonStep`, `comparisonCard()`, `advanceComparison()`, `loadOpponents()` and all opponent-related state (`opponents`, `isLoadingOpponents`)

4. Update `progressBar`: two steps (0.5 for score, 1.0 for details)

5. Start on `.score` instead of `.sentiment`

**File: `BHH/ViewModels/RatingViewModel.swift`**

6. Add `var selectedScore: Double = 5.0` property
7. Remove `currentSentiment`, `comparisonIndex`, `comparisons` properties
8. Replace `startRating()` — just reset state, no Elo initialization
9. Remove `getOpponents()` and `recordComparison()` methods
10. Update `submitRating()`:
    - Use `selectedScore` directly instead of `ratingEngine.normalizedScore()`
    - Derive sentiment string from score: `score >= 7 ? "liked" : score >= 4 ? "fine" : "disliked"`
    - Call a simplified submission (empty comparisons array, or new simpler RPC)

**Verification:**
- [ ] Rating flow shows slider → details (2 steps)
- [ ] Slider moves in 0.5 increments, displays score prominently
- [ ] Progress bar shows 2 steps
- [ ] Score value passes through to submission
- [ ] App compiles with no errors

**Anti-pattern guards:**
- Do NOT remove the `score` field from the Rating model or DB — it's the core field
- Do NOT change the slider to integers — 0.5 precision matches Beli-style granularity
- Do NOT remove tag/review functionality from details step

---

## Phase 2: Backend & Service Layer

**What to implement:**
Simplify the submission path — the score is now user-provided, not Elo-derived.

**File: `BHH/Services/SupabaseService.swift`**

1. Add a new simpler method `submitRating()` that doesn't require comparisons:
   ```swift
   func submitRating(
       userId: String,
       barberId: String,
       score: Double,
       sentiment: String,
       review: String?,
       tags: [String]
   ) async throws
   ```
   - Can call the existing RPC with an empty comparisons array, OR create a new simpler RPC

2. Check whether `submit_rating_with_comparisons` handles empty comparisons array gracefully:
   - If yes: reuse it, pass `[]` for comparisons
   - If no: create a new Supabase RPC `submit_rating` (simpler, no comparisons param)

**Supabase (if new RPC needed):**
3. Create `submit_rating` function that upserts into `ratings` table only

**File: `BHH/Services/RatingEngine.swift`**

4. Delete this file — no longer used (scores are direct input now)

**File: `BHH/ViewModels/RatingViewModel.swift`**

5. Remove `let ratingEngine = RatingEngine()` property
6. Remove Elo reconstruction in `loadRankings()` (the `eloMap` block)
7. Call new `submitRating()` service method

**Verification:**
- [ ] Rating submits successfully to Supabase with user-provided score
- [ ] Existing rankings still load and display correctly
- [ ] No references to RatingEngine remain in compiled code
- [ ] Scores appear in "Your Rankings" list after submission

**Anti-pattern guards:**
- Do NOT modify the `ratings` table schema — it already stores numeric scores
- Do NOT delete the `comparisons` table — old data lives there, just stop writing to it
- Do NOT change `fetchUserRankings()` — it reads from ratings table which is unchanged

---

## Phase 3: Cleanup & Polish

**What to implement:**
Remove dead code paths and ensure the full experience is coherent.

**Files to clean up:**
1. `BHH/Models/Rating.swift`:
   - Remove `Rating.Sentiment` enum IF nothing else uses it (check BarberDetailView, feed cards)
   - If Sentiment is displayed elsewhere, keep it but add `init(fromScore:)` convenience
   - Keep `Comparison` struct (existing data still decodes with it)
   - Keep `BarberTag` enum (still used in details step)

2. `BHH/Views/Rating/RatingFlowView.swift`:
   - Remove leftover helper methods (`sentimentForeground`, `sentimentBackground`, etc.)
   - Clean up unused imports

3. `BHH/Views/Rating/RateTabView.swift`:
   - Update subtitle text: "Tap a barber to rate on a 0-10 scale" (replace pairwise mention)

4. Verify display surfaces:
   - `BarberDetailView` — score display (ScoreBadge) should still work (reads numeric score)
   - `HomeView` feed cards — check if sentiment icon/label is shown; if so, derive from score
   - `ProfileView` ranked list — should be unchanged (reads score)
   - `SearchView` — any score display should be unchanged

5. Remove `RatingEngine.swift` from Xcode project if not done in Phase 2

**Verification:**
- [ ] Full app compiles with zero warnings related to rating
- [ ] Rate flow: tap barber → slider → tags/review → submit → appears in rankings
- [ ] BarberDetailView still shows scores correctly
- [ ] Feed still displays rating activity correctly
- [ ] No dead code references (grep for `RatingEngine`, `comparisonStep`, `sentimentStep`)

**Anti-pattern guards:**
- Do NOT remove ScoreBadge or score display components — they show the quantitative score
- Do NOT change how rankings are sorted or displayed — same 0-10 scale
- Do NOT modify other tabs' logic — only the rating input mechanism changes
