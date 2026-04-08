import Foundation

struct Rating: Identifiable, Hashable, Codable {
    let id: String
    let userId: String
    let barberId: String
    let score: Double       // 0.00-10.00 (Elo-derived)
    let sentiment: Sentiment
    let review: String?
    let tags: [String]
    let photos: [URL]
    let createdAt: Date

    enum Sentiment: String, Codable, CaseIterable {
        case liked
        case fine
        case disliked

        var label: String {
            switch self {
            case .liked: "Loved it!"
            case .fine: "It was okay"
            case .disliked: "Not great"
            }
        }

        var icon: String {
            switch self {
            case .liked: "hand.thumbsup.fill"
            case .fine: "hand.raised.fill"
            case .disliked: "hand.thumbsdown.fill"
            }
        }

        var color: String {
            switch self {
            case .liked: "green"
            case .fine: "yellow"
            case .disliked: "red"
            }
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, userId = "user_id", barberId = "barber_id"
        case score, sentiment, review, tags, photos
        case createdAt = "created_at"
    }
}

struct Comparison: Identifiable, Codable {
    let id: String
    let userId: String
    let winnerBarberId: String
    let loserBarberId: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, userId = "user_id"
        case winnerBarberId = "winner_barber_id"
        case loserBarberId = "loser_barber_id"
        case createdAt = "created_at"
    }
}

// MARK: - Available Tags

enum BarberTag: String, CaseIterable {
    case greatFade = "Great Fade"
    case cleanShop = "Clean Shop"
    case friendly = "Friendly"
    case quickService = "Quick Service"
    case goodPrice = "Good Price"
    case greatConversation = "Great Conversation"
    case modernStyles = "Modern Styles"
    case classicCuts = "Classic Cuts"
    case goodBeardWork = "Good Beard Work"
    case longWait = "Long Wait"
    case comfortableChair = "Comfortable Chair"
    case hotTowel = "Hot Towel"
}
