import Foundation

// MARK: - Recommendation DTOs

struct RecommendedBarber: Codable, Identifiable {
    let barberId: String
    let barberName: String
    let barberShopName: String?
    let barberPhotoUrl: String?
    let barberSpecialties: [String]?
    let predictedScore: Double
    let recommenderCount: Int

    var id: String { barberId }

    enum CodingKeys: String, CodingKey {
        case barberId = "barber_id"
        case barberName = "barber_name"
        case barberShopName = "barber_shop_name"
        case barberPhotoUrl = "barber_photo_url"
        case barberSpecialties = "barber_specialties"
        case predictedScore = "predicted_score"
        case recommenderCount = "recommender_count"
    }
}

struct TasteEntry: Codable, Identifiable {
    let specialty: String
    let avgScore: Double
    let count: Int

    var id: String { specialty }

    enum CodingKeys: String, CodingKey {
        case specialty
        case avgScore = "avg_score"
        case count
    }
}

// MARK: - SupabaseService + Recommendations

extension SupabaseService {
    func fetchRecommendations(userId: String, limit: Int = 10) async throws -> [RecommendedBarber] {
        try await callRPC("recommended_barbers", params: [
            "p_user_id": userId,
            "p_limit": limit
        ])
    }

    func fetchTasteProfile(userId: String) async throws -> [TasteEntry] {
        try await callRPC("taste_profile", params: ["p_user_id": userId])
    }

    func fetchTasteMatch(userA: String, userB: String) async throws -> Int? {
        let results: [TasteMatchResult] = try await callRPC("taste_match", params: [
            "p_user_a": userA,
            "p_user_b": userB
        ])
        return results.first?.tasteMatch
    }
}

private struct TasteMatchResult: Codable {
    let tasteMatch: Int?

    enum CodingKeys: String, CodingKey {
        case tasteMatch = "taste_match"
    }
}
