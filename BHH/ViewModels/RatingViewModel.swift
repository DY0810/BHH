import Foundation
import Observation

@MainActor @Observable
final class RatingViewModel {
    private(set) var rankings: [RankedBarber] = []
    private(set) var isLoading = false
    private(set) var isSubmitting = false
    private(set) var error: String?

    // Rating flow state
    var selectedScore: Double = 5.0
    var selectedTags: Set<String> = []
    var reviewText = ""

    private let service = SupabaseService.shared

    // MARK: - Load Rankings

    func loadRankings() async {
        guard let userId = service.currentUser?.id else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            rankings = try await service.fetchUserRankings(userId: userId)
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - Rating Flow

    func startRating(barber: Barber) {
        selectedScore = 5.0
        selectedTags = []
        reviewText = ""
        error = nil
    }

    // MARK: - Submit

    func submitRating(barberId: String) async {
        guard let userId = service.currentUser?.id else { return }

        isSubmitting = true
        defer { isSubmitting = false }

        // Clamp and round to nearest 0.5 to guard against floating-point drift at slider extremes
        let score = (min(max(selectedScore, 0.0), 10.0) * 2).rounded() / 2
        let sentiment = score >= 7 ? "liked" : score >= 4 ? "fine" : "disliked"

        do {
            // Submit rating with direct score, no comparisons
            try await service.submitRatingWithComparisons(
                userId: userId,
                barberId: barberId,
                score: score,
                sentiment: sentiment,
                review: reviewText.isEmpty ? nil : reviewText,
                tags: Array(selectedTags),
                comparisons: []
            )

            // Refresh rankings
            await loadRankings()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
