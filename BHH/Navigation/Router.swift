import SwiftUI

/// Lightweight wrapper so we can use a barber ID as a NavigationLink value
/// without needing the full Barber model.
struct BarberNavID: Hashable {
    let id: String
}

/// Filter used for quick-action navigation from the Home tab.
enum BarberListFilter: String, Identifiable, Hashable {
    case topRated
    case nearby
    case newest
    case trending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .topRated: "Top Rated"
        case .nearby: "Nearby"
        case .newest: "New"
        case .trending: "Trending"
        }
    }
}
