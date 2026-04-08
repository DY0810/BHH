import Foundation
import Observation

@MainActor @Observable
final class ProfileViewModel {
    private(set) var profile: UserProfile?
    private(set) var rankings: [RankedBarber] = []
    private(set) var wishlist: [Barber] = []
    private(set) var tasteEntries: [TasteEntry] = []
    private(set) var followerCount = 0
    private(set) var followingCount = 0
    private(set) var isLoading = false
    private(set) var error: String?

    private let service = SupabaseService.shared

    func updateProfile(displayName: String, bio: String) async {
        do {
            try await service.updateProfile(displayName: displayName, bio: bio)
            // Refresh profile data
            if let userId = service.currentUser?.id {
                profile = try await service.fetchProfile(userId: userId)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func load() async {
        guard let userId = service.currentUser?.id else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            // Single RPC call instead of 6 parallel requests
            let data = try await service.fetchProfileData(userId: userId)
            profile = data.profile
            rankings = data.rankings
            wishlist = data.wishlist
            tasteEntries = data.taste
            followerCount = data.followerCount
            followingCount = data.followingCount
        } catch {
            // Fallback to individual requests if combined RPC fails
            do {
                async let profileResult = service.fetchProfile(userId: userId)
                async let rankingsResult = service.fetchUserRankings(userId: userId)
                async let wishlistResult = service.fetchWishlist(userId: userId)
                async let followerResult = service.fetchFollowerCount(userId: userId)
                async let followingResult = service.fetchFollowingCount(userId: userId)
                async let tasteResult = service.fetchTasteProfile(userId: userId)

                profile = try await profileResult
                rankings = try await rankingsResult
                wishlist = try await wishlistResult
                followerCount = try await followerResult
                followingCount = try await followingResult
                tasteEntries = try await tasteResult
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
