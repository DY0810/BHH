import Foundation

struct UserProfile: Identifiable, Hashable, Codable {
    let id: String
    let username: String
    let displayName: String?
    let avatarURL: URL?
    let bio: String?
    let role: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, username
        case displayName = "display_name"
        case avatarURL = "avatar_url"
        case bio, role
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        username = try c.decode(String.self, forKey: .username)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        avatarURL = try c.decodeIfPresent(URL.self, forKey: .avatarURL)
        bio = try c.decodeIfPresent(String.self, forKey: .bio)
        role = try c.decodeIfPresent(String.self, forKey: .role) ?? "user"
        createdAt = try c.decode(Date.self, forKey: .createdAt)
    }

    init(id: String, username: String, displayName: String?, avatarURL: URL?, bio: String?, role: String = "user", createdAt: Date) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.bio = bio
        self.role = role
        self.createdAt = createdAt
    }
}

extension UserProfile {
    static let sample = UserProfile(
        id: "user-1",
        username: "dylan",
        displayName: "Dylan" as String?,
        avatarURL: nil,
        bio: "Looking for the best cuts in NYC",
        role: "user",
        createdAt: .now
    )
}
