import Foundation

struct BarberPhoto: Identifiable, Codable {
    let id: String
    let barberId: String
    let userId: String
    let photoUrl: String
    let caption: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case barberId = "barber_id"
        case userId = "user_id"
        case photoUrl = "photo_url"
        case caption
        case createdAt = "created_at"
    }
}
