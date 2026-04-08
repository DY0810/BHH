import Foundation
import CoreLocation

struct Barber: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let shopName: String
    let bio: String?
    let photoURL: URL?
    let latitude: Double
    let longitude: Double
    let address: String
    let city: String
    let phone: String?
    let instagram: String?
    let specialties: [String]
    let photoName: String?
    let placeId: String?
    let createdAt: Date
    let distanceMiles: Double?
    let avgScore: Double?
    let totalRatings: Int?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, shopName = "shop_name", bio
        case photoURL = "photo_url"
        case latitude, longitude, address, city, phone, instagram
        case photoName = "photo_name"
        case placeId = "place_id"
        case specialties, createdAt = "created_at"
        case distanceMiles = "distance_miles"
        case avgScore = "avg_score"
        case totalRatings = "total_ratings"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        shopName = try c.decodeIfPresent(String.self, forKey: .shopName) ?? ""
        bio = try c.decodeIfPresent(String.self, forKey: .bio)
        photoURL = try c.decodeIfPresent(URL.self, forKey: .photoURL)
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude) ?? 0
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude) ?? 0
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        city = try c.decodeIfPresent(String.self, forKey: .city) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone)
        instagram = try c.decodeIfPresent(String.self, forKey: .instagram)
        photoName = try c.decodeIfPresent(String.self, forKey: .photoName)
        placeId = try c.decodeIfPresent(String.self, forKey: .placeId)
        specialties = try c.decodeIfPresent([String].self, forKey: .specialties) ?? []
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        distanceMiles = try c.decodeIfPresent(Double.self, forKey: .distanceMiles)
        avgScore = try c.decodeIfPresent(Double.self, forKey: .avgScore)
        totalRatings = try c.decodeIfPresent(Int.self, forKey: .totalRatings)
    }

    init(id: String, name: String, shopName: String, bio: String?, photoURL: URL?,
         latitude: Double, longitude: Double, address: String, city: String,
         phone: String?, instagram: String?, photoName: String? = nil, placeId: String? = nil,
         specialties: [String], createdAt: Date,
         distanceMiles: Double? = nil, avgScore: Double? = nil, totalRatings: Int? = nil) {
        self.id = id
        self.name = name
        self.shopName = shopName
        self.bio = bio
        self.photoURL = photoURL
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.city = city
        self.phone = phone
        self.instagram = instagram
        self.photoName = photoName
        self.placeId = placeId
        self.specialties = specialties
        self.createdAt = createdAt
        self.distanceMiles = distanceMiles
        self.avgScore = avgScore
        self.totalRatings = totalRatings
    }
}

// MARK: - Sample Data

extension Barber {
    static let samples: [Barber] = [
        Barber(
            id: "1",
            name: "Bolt Barbers",
            shopName: "DTLA Historic Core",
            bio: "Authentic old-school barbershop specializing in traditional barbering with vintage vibes.",
            photoURL: nil,
            latitude: 34.0462,
            longitude: -118.2497,
            address: "460 S Spring St",
            city: "Los Angeles",
            phone: "(213) 232-4715",
            instagram: "@boltbarbers",
            specialties: ["Classic Cuts", "Straight Razor Shave", "Hot Towel Shave"],
            createdAt: .now
        ),
        Barber(
            id: "2",
            name: "Ace of Fades",
            shopName: "Fairfax",
            bio: "Popular Melrose Ave barbershop specializing in precision fades and creative designs.",
            photoURL: nil,
            latitude: 34.0835,
            longitude: -118.3520,
            address: "7518 Melrose Ave",
            city: "Los Angeles",
            phone: "(323) 852-3942",
            instagram: "@aceoffadesla",
            specialties: ["Skin Fades", "Tapers", "Hair Design"],
            createdAt: .now
        ),
        Barber(
            id: "3",
            name: "Gornik & Drucker",
            shopName: "Beverly Hills",
            bio: "Legendary barbershop serving Hollywood's elite for decades at The Maybourne Beverly Hills.",
            photoURL: nil,
            latitude: 34.0696,
            longitude: -118.3981,
            address: "225 N Canon Dr",
            city: "Beverly Hills",
            phone: "(310) 860-7819",
            instagram: "@gornikanddrucker",
            specialties: ["Classic Cuts", "Straight Razor Shave", "Hot Towel Shave"],
            createdAt: .now
        ),
        Barber(
            id: "4",
            name: "Blind Barber",
            shopName: "Culver City",
            bio: "Iconic barbershop-speakeasy combo. Quality cuts in front, secret lounge in back.",
            photoURL: nil,
            latitude: 34.0158,
            longitude: -118.4069,
            address: "10797 Washington Blvd",
            city: "Culver City",
            phone: "(310) 841-6679",
            instagram: "@blindbarber_la",
            specialties: ["Classic Cuts", "Fades", "Hot Towel Shave"],
            createdAt: .now
        ),
        Barber(
            id: "5",
            name: "The Lodge Barber Co.",
            shopName: "Rose Park",
            bio: "Community barbershop serving Long Beach for over 11 years. Open 7 days a week.",
            photoURL: nil,
            latitude: 33.7827,
            longitude: -118.1546,
            address: "2726 E 10th St",
            city: "Long Beach",
            phone: "(562) 434-3431",
            instagram: nil,
            specialties: ["Fades", "Beard Trim", "Classic Cuts"],
            createdAt: .now
        ),
    ]
}
