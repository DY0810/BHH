import Foundation
import Observation

@MainActor @Observable
final class RecommendationViewModel {
    private(set) var recommendations: [RecommendedBarber] = []
    private(set) var isLoading = false
    private(set) var hasEnoughRatings = false

    private let service = SupabaseService.shared
    private let minimumRatings = 5

    private var lastLoadTime: Date?

    func load(forceRefresh: Bool = false) async {
        // Staleness check — skip if fresh, but re-check if user didn't have enough ratings
        if !forceRefresh, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 60,
           hasEnoughRatings, !recommendations.isEmpty {
            return
        }

        guard let userId = service.currentUser?.id else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            // Check if user has enough ratings
            let rankings = try await service.fetchUserRankings(userId: userId)
            hasEnoughRatings = rankings.count >= minimumRatings
            guard hasEnoughRatings else { return }

            recommendations = try await service.fetchRecommendations(userId: userId)
        } catch {
            // Silently fail — recommendations are supplementary
        }
        lastLoadTime = Date()
    }
}
