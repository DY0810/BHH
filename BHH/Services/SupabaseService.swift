import Foundation
import Observation

// MARK: - Supabase Configuration
//
// Values sourced from `Secrets` (see BHH/Config/Secrets.swift, gitignored).
// Copy BHH/Config/README.md's template if the file is missing.

enum SupabaseConfig {
    static let url = Secrets.supabaseURL
    static let anonKey = Secrets.supabaseAnonKey

    static var apiURL: URL { url.appendingPathComponent("rest/v1") }
    static var authURL: URL { url.appendingPathComponent("auth/v1") }
    static var rpcURL: URL { apiURL.appendingPathComponent("rpc") }
}

// MARK: - API Errors

enum APIError: LocalizedError {
    case invalidResponse
    case httpError(Int, String)
    case decodingError(Error)
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "Invalid server response"
        case .httpError(let code, let msg): "HTTP \(code): \(msg)"
        case .decodingError(let err): "Decoding error: \(err.localizedDescription)"
        case .networkError(let err): "Network error: \(err.localizedDescription)"
        }
    }
}

// MARK: - Supabase Service

@MainActor @Observable
final class SupabaseService {
    static let shared = SupabaseService()

    private(set) var currentUser: AuthUser?
    var isAuthenticated: Bool { currentUser != nil }

    private let session = URLSession.shared

    // Cached date formatters — allocated once, reused on every decode
    private nonisolated(unsafe) static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private nonisolated(unsafe) static let isoWithoutFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            if let date = SupabaseService.isoWithFractional.date(from: str) { return date }
            if let date = SupabaseService.isoWithoutFractional.date(from: str) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode date: \(str)")
        }
        return d
    }()

    private init() {}

    // MARK: - Test User (MVP)

    #if DEBUG
    /// Auto sign-in as test user — skip auth screen entirely.
    /// Credentials sourced from `BHH_TEST_EMAIL` / `BHH_TEST_PASSWORD` environment
    /// variables (configure via Xcode scheme → Run → Arguments → Environment Variables).
    func signInTestUser() async {
        let env = ProcessInfo.processInfo.environment
        guard let email = env["BHH_TEST_EMAIL"], !email.isEmpty,
              let password = env["BHH_TEST_PASSWORD"], !password.isEmpty else {
            print("signInTestUser: set BHH_TEST_EMAIL and BHH_TEST_PASSWORD in the Xcode scheme to use auto sign-in.")
            return
        }
        do {
            try await signIn(email: email, password: password)
        } catch {
            print("Test user sign-in failed: \(error.localizedDescription)")
        }
    }
    #endif

    // MARK: - Authentication

    func signUp(email: String, password: String) async throws {
        let url = SupabaseConfig.authURL.appendingPathComponent("signup")
        let body = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        let req = request(url: url, method: "POST", body: body)

        // When email confirmation is disabled, Supabase returns tokens + user.
        // When enabled, it returns just the user object (no tokens).
        // Try full auth response first, fall back to sign-in if signup succeeded.
        do {
            let response: AuthResponse = try await perform(req)
            saveSession(response)
        } catch APIError.decodingError {
            // Signup succeeded but no tokens (email confirmation enabled).
            // Auto sign-in to get tokens.
            try await signIn(email: email, password: password)
            return  // signIn already calls ensureProfileExists
        }

        // Create profile row for new user (fire-and-forget)
        Task { await ensureProfileExists() }
    }

    /// Sign up as a barber — creates auth user, profile with role='barber', and barber row.
    func signUpAsBarber(email: String, password: String, barberName: String, shopName: String, address: String, city: String, phone: String?, instagram: String?, specialties: [String]) async throws {
        // 1. Sign up normally (reuse existing signUp method)
        try await signUp(email: email, password: password)

        // 2. Update profile role to 'barber'
        guard let user = currentUser else { throw APIError.invalidResponse }
        var profileComponents = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("profiles"), resolvingAgainstBaseURL: false)!
        profileComponents.queryItems = [URLQueryItem(name: "id", value: "eq.\(user.id)")]
        let roleBody = try JSONSerialization.data(withJSONObject: ["role": "barber"])
        let profileReq = request(url: profileComponents.url!, method: "PATCH", body: roleBody, token: user.accessToken)
        _ = try await session.data(for: profileReq)

        // 3. Create barber row with owner_id
        let barberURL = SupabaseConfig.apiURL.appendingPathComponent("barbers")
        var barberParams: [String: Any] = [
            "name": barberName,
            "shop_name": shopName,
            "address": address,
            "city": city,
            "specialties": specialties,
            "owner_id": user.id
        ]
        if let phone { barberParams["phone"] = phone }
        if let instagram { barberParams["instagram"] = instagram }
        let barberBody = try JSONSerialization.data(withJSONObject: barberParams)
        let barberReq = request(url: barberURL, method: "POST", body: barberBody, token: user.accessToken)
        _ = try await session.data(for: barberReq)
    }

    func signIn(email: String, password: String) async throws {
        var components = URLComponents(url: SupabaseConfig.authURL.appendingPathComponent("token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "password")]
        let body = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        let req = request(url: components.url!, method: "POST", body: body)
        let response: AuthResponse = try await perform(req)
        saveSession(response)

        // Ensure profile row exists (fire-and-forget, don't block login)
        Task { await ensureProfileExists() }
    }

    func resetPassword(email: String) async throws {
        let url = SupabaseConfig.authURL.appendingPathComponent("recover")
        let body = try JSONSerialization.data(withJSONObject: ["email": email])
        let req = request(url: url, method: "POST", body: body)
        let (_, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.httpError(0, "Failed to send reset email")
        }
    }

    func signOut() {
        if let token = currentUser?.accessToken {
            Task {
                let url = SupabaseConfig.authURL.appendingPathComponent("logout")
                let req = request(url: url, method: "POST", token: token)
                _ = try? await session.data(for: req)
            }
        }
        currentUser = nil
        KeychainHelper.deleteAll()
    }

    func restoreSession() async {
        guard let token = KeychainHelper.read(.accessToken),
              KeychainHelper.read(.userId) != nil else { return }

        let url = SupabaseConfig.authURL.appendingPathComponent("user")
        let req = request(url: url, token: token)

        do {
            let user: UserResponse = try await perform(req)
            currentUser = AuthUser(id: user.id, email: user.email, accessToken: token)
            Task { await ensureProfileExists() }
        } catch {
            KeychainHelper.deleteAll()
        }
    }

    /// Creates a profile row if one doesn't exist yet. Uses Supabase upsert
    /// with on-conflict resolution so it's safe to call on every login.
    private func ensureProfileExists() async {
        guard let user = currentUser else { return }

        let emailPrefix = user.email?.components(separatedBy: "@").first ?? "user"
        let username = "\(emailPrefix)_\(user.id.prefix(6))"
        let displayName = username.capitalized

        let url = SupabaseConfig.apiURL.appendingPathComponent("profiles")
        let params: [String: Any] = [
            "id": user.id,
            "username": username,
            "display_name": displayName
        ]

        guard let body = try? JSONSerialization.data(withJSONObject: params) else { return }

        var req = request(url: url, method: "POST", body: body, token: user.accessToken)
        // on_conflict=id means: if the profile already exists, do nothing (ignore)
        req.setValue("resolution=ignore-duplicates", forHTTPHeaderField: "Prefer")

        _ = try? await session.data(for: req)
    }

    private func saveSession(_ response: AuthResponse) {
        currentUser = AuthUser(
            id: response.user.id,
            email: response.user.email,
            accessToken: response.accessToken
        )
        KeychainHelper.save(response.accessToken, for: .accessToken)
        KeychainHelper.save(response.refreshToken, for: .refreshToken)
        KeychainHelper.save(response.user.id, for: .userId)
        if let email = response.user.email {
            KeychainHelper.save(email, for: .userEmail)
        }
    }

    // MARK: - Request Builder

    private func request(url: URL, method: String = "GET", body: Data? = nil, token: String? = nil) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        let authToken = token ?? currentUser?.accessToken ?? SupabaseConfig.anonKey
        req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = body
        return req
    }

    private func perform<T: Decodable>(_ req: URLRequest, allowRetry: Bool = true) async throws -> T {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw APIError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        // Auto-refresh token on 401 and retry once
        if http.statusCode == 401, allowRetry {
            if await refreshAccessToken() {
                // Rebuild request with new token
                var retryReq = req
                let newToken = currentUser?.accessToken ?? SupabaseConfig.anonKey
                retryReq.setValue("Bearer \(newToken)", forHTTPHeaderField: "Authorization")
                return try await perform(retryReq, allowRetry: false)
            }
        }

        guard 200..<300 ~= http.statusCode else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.httpError(http.statusCode, msg)
        }

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    /// Performs a request that returns no meaningful body (void RPCs, DELETE, etc.)
    private func performVoid(_ req: URLRequest, allowRetry: Bool = true) async throws {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw APIError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        if http.statusCode == 401, allowRetry {
            if await refreshAccessToken() {
                var retryReq = req
                let newToken = currentUser?.accessToken ?? SupabaseConfig.anonKey
                retryReq.setValue("Bearer \(newToken)", forHTTPHeaderField: "Authorization")
                return try await performVoid(retryReq, allowRetry: false)
            }
        }

        guard 200..<300 ~= http.statusCode else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.httpError(http.statusCode, msg)
        }
    }

    /// Attempts to refresh the access token using the stored refresh token.
    /// Returns true if refresh succeeded, false otherwise.
    @discardableResult
    private func refreshAccessToken() async -> Bool {
        guard let refreshToken = KeychainHelper.read(.refreshToken) else { return false }

        var components = URLComponents(url: SupabaseConfig.authURL.appendingPathComponent("token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
        guard let body = try? JSONSerialization.data(withJSONObject: ["refresh_token": refreshToken]) else { return false }
        let req = request(url: components.url!, method: "POST", body: body)

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else { return false }
            let authResponse = try decoder.decode(AuthResponse.self, from: data)
            saveSession(authResponse)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Barber Discovery (Google Places via Edge Function)

    func discoverBarbers(latitude: Double, longitude: Double, radiusMeters: Int = 16000) async throws -> [Barber] {
        let url = SupabaseConfig.url.appendingPathComponent("functions/v1/discover-barbers")
        let params: [String: Any] = ["lat": latitude, "lng": longitude, "radius_meters": radiusMeters]
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body)
        return try await perform(req)
    }

    // MARK: - Barbers

    func fetchNearbyBarbers(latitude: Double, longitude: Double, radiusMiles: Double = 5.0) async throws -> [Barber] {
        let url = SupabaseConfig.rpcURL.appendingPathComponent("nearby_barbers")
        let params: [String: Any] = ["lat": latitude, "lng": longitude, "radius_miles": radiusMiles]
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body)
        return try await perform(req)
    }

    func fetchAllBarbers(limit: Int = 200, orderBy: String = "name.asc") async throws -> [Barber] {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barbers"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "order", value: orderBy),
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        let req = request(url: components.url!)
        return try await perform(req)
    }

    func fetchTopRatedBarbers(limit: Int = 20, offset: Int = 0) async throws -> [Barber] {
        let params: [String: Any] = ["p_limit": limit, "p_offset": offset]
        return try await callRPC("top_rated_barbers", params: params)
    }

    func searchBarbers(query: String, latitude: Double? = nil, longitude: Double? = nil, limit: Int = 20) async throws -> [Barber] {
        var params: [String: Any] = ["p_query": query, "p_limit": limit]
        if let latitude, let longitude {
            params["p_lat"] = latitude
            params["p_lng"] = longitude
        }
        return try await callRPC("search_barbers", params: params)
    }

    func fetchBarbers(ids: [String]) async throws -> [Barber] {
        guard !ids.isEmpty else { return [] }
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barbers"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "id", value: "in.(\(ids.joined(separator: ",")))"),
            URLQueryItem(name: "select", value: "*")
        ]
        let req = request(url: components.url!)
        return try await perform(req)
    }

    func fetchBarber(id: String) async throws -> Barber {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barbers"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "id", value: "eq.\(id)"),
            URLQueryItem(name: "select", value: "*")
        ]
        var req = request(url: components.url!)
        req.setValue("application/vnd.pgrst.object+json", forHTTPHeaderField: "Accept")
        return try await perform(req)
    }

    // MARK: - Ratings

    func fetchUserRankings(userId: String) async throws -> [RankedBarber] {
        let url = SupabaseConfig.rpcURL.appendingPathComponent("user_rankings")
        let params = ["p_user_id": userId]
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body)
        return try await perform(req)
    }

    /// Submits a rating and all comparisons in a single RPC call (one round-trip).
    func submitRatingWithComparisons(
        userId: String,
        barberId: String,
        score: Double,
        sentiment: String,
        review: String?,
        tags: [String],
        comparisons: [(winnerId: String, loserId: String)]
    ) async throws {
        let comps = comparisons.map { ["winner_barber_id": $0.winnerId, "loser_barber_id": $0.loserId] }
        let params: [String: Any] = [
            "p_user_id": userId,
            "p_barber_id": barberId,
            "p_score": score,
            "p_sentiment": sentiment,
            "p_review": review as Any,
            "p_tags": tags,
            "p_comparisons": comps
        ]
        try await callRPCVoid("submit_rating_with_comparisons", params: params)
    }

    // MARK: - Feed

    func fetchFeed(userId: String, limit: Int = 20, offset: Int = 0) async throws -> [FeedRow] {
        let url = SupabaseConfig.rpcURL.appendingPathComponent("user_feed")
        let params: [String: Any] = ["p_user_id": userId, "p_limit": limit, "p_offset": offset]
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body)
        return try await perform(req)
    }

    // MARK: - Barber Stats

    func fetchBarberStats(barberId: String, userId: String?) async throws -> BarberStats {
        let url = SupabaseConfig.rpcURL.appendingPathComponent("barber_stats")
        var params: [String: Any] = ["p_barber_id": barberId]
        if let userId { params["p_user_id"] = userId }
        let body = try JSONSerialization.data(withJSONObject: params)
        var req = request(url: url, method: "POST", body: body)
        req.setValue("application/vnd.pgrst.object+json", forHTTPHeaderField: "Accept")
        return try await perform(req)
    }

    // MARK: - Follows

    func follow(userId: String, targetId: String) async throws {
        let url = SupabaseConfig.apiURL.appendingPathComponent("follows")
        let params = ["follower_id": userId, "following_id": targetId]
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
        let _: [EmptyResponse] = try await perform(req)
    }

    func unfollow(userId: String, targetId: String) async throws {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("follows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "follower_id", value: "eq.\(userId)"),
            URLQueryItem(name: "following_id", value: "eq.\(targetId)")
        ]
        let req = request(url: components.url!, method: "DELETE", token: currentUser?.accessToken)
        let (_, _) = try await session.data(for: req)
    }

    // MARK: - Wishlist

    func addToWishlist(userId: String, barberId: String) async throws {
        let url = SupabaseConfig.apiURL.appendingPathComponent("wishlists")
        let params = ["user_id": userId, "barber_id": barberId]
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
        let _: [EmptyResponse] = try await perform(req)
    }

    func isOnWishlist(userId: String, barberId: String) async -> Bool {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("wishlists"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "eq.\(userId)"),
            URLQueryItem(name: "barber_id", value: "eq.\(barberId)"),
            URLQueryItem(name: "select", value: "barber_id")
        ]
        var req = request(url: components.url!)
        req.setValue("head-count", forHTTPHeaderField: "Prefer")
        guard let (_, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              let countStr = http.value(forHTTPHeaderField: "content-range"),
              let total = countStr.split(separator: "/").last.flatMap({ Int($0) })
        else { return false }
        return total > 0
    }

    func removeFromWishlist(userId: String, barberId: String) async throws {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("wishlists"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "eq.\(userId)"),
            URLQueryItem(name: "barber_id", value: "eq.\(barberId)")
        ]
        let req = request(url: components.url!, method: "DELETE", token: currentUser?.accessToken)
        let (_, _) = try await session.data(for: req)
    }

    // MARK: - Profile

    func fetchFollowerCount(userId: String) async throws -> Int {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("follows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "following_id", value: "eq.\(userId)"),
            URLQueryItem(name: "select", value: "count")
        ]
        var req = request(url: components.url!)
        req.setValue("head-count", forHTTPHeaderField: "Prefer")
        let (_, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse,
              let countStr = http.value(forHTTPHeaderField: "content-range"),
              let total = countStr.split(separator: "/").last.flatMap({ Int($0) })
        else { return 0 }
        return total
    }

    func fetchFollowingCount(userId: String) async throws -> Int {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("follows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "follower_id", value: "eq.\(userId)"),
            URLQueryItem(name: "select", value: "count")
        ]
        var req = request(url: components.url!)
        req.setValue("head-count", forHTTPHeaderField: "Prefer")
        let (_, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse,
              let countStr = http.value(forHTTPHeaderField: "content-range"),
              let total = countStr.split(separator: "/").last.flatMap({ Int($0) })
        else { return 0 }
        return total
    }

    func fetchWishlist(userId: String) async throws -> [Barber] {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("wishlists"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "eq.\(userId)"),
            URLQueryItem(name: "select", value: "barber_id,barbers(*)")
        ]
        let req = request(url: components.url!)
        let rows: [WishlistRow] = try await perform(req)
        return rows.compactMap(\.barbers)
    }

    // MARK: - Profile

    func fetchProfile(userId: String) async throws -> UserProfile {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("profiles"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "id", value: "eq.\(userId)"),
            URLQueryItem(name: "select", value: "*")
        ]
        var req = request(url: components.url!)
        req.setValue("application/vnd.pgrst.object+json", forHTTPHeaderField: "Accept")
        return try await perform(req)
    }

    /// Fetches all profile data in a single RPC call (profile, rankings, wishlist, taste, counts).
    func fetchProfileData(userId: String) async throws -> ProfileData {
        let url = SupabaseConfig.rpcURL.appendingPathComponent("profile_data")
        let body = try JSONSerialization.data(withJSONObject: ["p_user_id": userId])
        var req = request(url: url, method: "POST", body: body)
        req.setValue("application/vnd.pgrst.object+json", forHTTPHeaderField: "Accept")
        return try await perform(req)
    }

    func uploadAvatar(imageData: Data) async throws -> URL {
        guard let user = currentUser else { throw APIError.invalidResponse }
        let path = "avatars/\(user.id).jpg"
        let storageURL = SupabaseConfig.url.appendingPathComponent("storage/v1/object/\(path)")
        var req = URLRequest(url: storageURL)
        req.httpMethod = "POST"
        req.httpBody = imageData
        req.setValue("Bearer \(user.accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("true", forHTTPHeaderField: "x-upsert")
        let (_, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.httpError(0, "Failed to upload avatar")
        }
        let publicURL = SupabaseConfig.url.appendingPathComponent("storage/v1/object/public/\(path)")
        // Update profile with avatar URL
        try await updateProfile(avatarURL: publicURL.absoluteString)
        return publicURL
    }

    func followBarber(barberId: String) async throws {
        guard let user = currentUser else { return }
        let url = SupabaseConfig.apiURL.appendingPathComponent("barber_follows")
        let params: [String: Any] = ["user_id": user.id, "barber_id": barberId]
        let body = try JSONSerialization.data(withJSONObject: params)
        var req = request(url: url, method: "POST", body: body, token: user.accessToken)
        req.setValue("resolution=ignore-duplicates", forHTTPHeaderField: "Prefer")
        _ = try await session.data(for: req)
    }

    func unfollowBarber(barberId: String) async throws {
        guard let user = currentUser else { return }
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barber_follows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "eq.\(user.id)"),
            URLQueryItem(name: "barber_id", value: "eq.\(barberId)")
        ]
        let req = request(url: components.url!, method: "DELETE", token: user.accessToken)
        _ = try await session.data(for: req)
    }

    func fetchFollowedBarbers() async throws -> [Barber] {
        guard let user = currentUser else { return [] }
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barber_follows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "eq.\(user.id)"),
            URLQueryItem(name: "select", value: "barber_id,barbers(*)")
        ]
        let req = request(url: components.url!)
        let rows: [BarberFollowRow] = try await perform(req)
        return rows.compactMap(\.barbers)
    }

    func isFollowing(barberId: String) async -> Bool {
        guard let user = currentUser else { return false }
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barber_follows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "eq.\(user.id)"),
            URLQueryItem(name: "barber_id", value: "eq.\(barberId)"),
            URLQueryItem(name: "select", value: "count")
        ]
        var req = request(url: components.url!)
        req.setValue("head-count", forHTTPHeaderField: "Prefer")
        guard let (_, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              let countStr = http.value(forHTTPHeaderField: "content-range"),
              let total = countStr.split(separator: "/").last.flatMap({ Int($0) })
        else { return false }
        return total > 0
    }

    func updateProfile(displayName: String? = nil, bio: String? = nil, avatarURL: String? = nil) async throws {
        guard let user = currentUser else { return }
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("profiles"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "id", value: "eq.\(user.id)")
        ]
        var params: [String: Any] = [:]
        if let displayName { params["display_name"] = displayName }
        if let bio { params["bio"] = bio }
        if let avatarURL { params["avatar_url"] = avatarURL }
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: components.url!, method: "PATCH", body: body, token: user.accessToken)
        _ = try? await session.data(for: req)
    }

    // MARK: - Barber Reviews

    func fetchBarberReviews(barberId: String) async throws -> [BarberReview] {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("ratings"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "barber_id", value: "eq.\(barberId)"),
            URLQueryItem(name: "select", value: "*,profiles(username,display_name,avatar_url)"),
            URLQueryItem(name: "order", value: "created_at.desc"),
            URLQueryItem(name: "limit", value: "20")
        ]
        let req = request(url: components.url!)
        return try await perform(req)
    }

    // MARK: - RPC Helper

    func callRPC<T: Decodable>(_ functionName: String, params: [String: Any] = [:]) async throws -> T {
        let url = SupabaseConfig.rpcURL.appendingPathComponent(functionName)
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
        return try await perform(req)
    }

    func callRPCVoid(_ functionName: String, params: [String: Any] = [:]) async throws {
        let url = SupabaseConfig.rpcURL.appendingPathComponent(functionName)
        let body = try JSONSerialization.data(withJSONObject: params)
        let req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
        try await performVoid(req)
    }

    // MARK: - Barber Photos

    /// Upload a barber photo to storage and insert a record into barber_photos.
    func uploadBarberPhoto(barberId: String, imageData: Data) async throws -> BarberPhoto {
        guard let user = currentUser else { throw APIError.invalidResponse }
        let photoId = UUID().uuidString
        let path = "barber-photos/\(barberId)/\(photoId).jpg"

        // Upload to storage (same pattern as uploadAvatar)
        let storageURL = SupabaseConfig.url.appendingPathComponent("storage/v1/object/\(path)")
        var uploadReq = URLRequest(url: storageURL)
        uploadReq.httpMethod = "POST"
        uploadReq.httpBody = imageData
        uploadReq.setValue("Bearer \(user.accessToken)", forHTTPHeaderField: "Authorization")
        uploadReq.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        uploadReq.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        uploadReq.setValue("true", forHTTPHeaderField: "x-upsert")
        let (_, uploadResp) = try await session.data(for: uploadReq)
        guard let http = uploadResp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.httpError(0, "Failed to upload barber photo")
        }
        let publicURL = SupabaseConfig.url.appendingPathComponent("storage/v1/object/public/\(path)")

        // Insert record into barber_photos table
        let url = SupabaseConfig.apiURL.appendingPathComponent("barber_photos")
        let params: [String: Any] = [
            "barber_id": barberId,
            "user_id": user.id,
            "photo_url": publicURL.absoluteString
        ]
        let body = try JSONSerialization.data(withJSONObject: params)
        var req = request(url: url, method: "POST", body: body, token: user.accessToken)
        req.setValue("return=representation", forHTTPHeaderField: "Prefer")
        req.setValue("application/vnd.pgrst.object+json", forHTTPHeaderField: "Accept")
        return try await perform(req)
    }

    /// Fetch all photos for a barber, ordered by most recent first.
    func fetchBarberPhotos(barberId: String) async throws -> [BarberPhoto] {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barber_photos"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "barber_id", value: "eq.\(barberId)"),
            URLQueryItem(name: "order", value: "created_at.desc")
        ]
        let req = request(url: components.url!)
        return try await perform(req)
    }

    /// Delete a barber photo by its id.
    func deleteBarberPhoto(id: String) async throws {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("barber_photos"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "id", value: "eq.\(id)")]
        let req = request(url: components.url!, method: "DELETE", token: currentUser?.accessToken)
        _ = try await session.data(for: req)
    }

    // MARK: - Push Token Registration

    func registerDeviceToken(userId: String, token: String) async throws {
        let url = SupabaseConfig.apiURL.appendingPathComponent("device_tokens")
        let params: [String: Any] = [
            "user_id": userId,
            "token": token,
            "platform": "ios"
        ]
        let body = try JSONSerialization.data(withJSONObject: params)
        var req = request(url: url, method: "POST", body: body, token: currentUser?.accessToken)
        req.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        try await performVoid(req)
    }

    func removeDeviceToken(userId: String, token: String) async throws {
        var components = URLComponents(url: SupabaseConfig.apiURL.appendingPathComponent("device_tokens"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "eq.\(userId)"),
            URLQueryItem(name: "token", value: "eq.\(token)")
        ]
        let req = request(url: components.url!, method: "DELETE", token: currentUser?.accessToken)
        try await performVoid(req)
    }
}

// MARK: - DTOs

struct RankedBarber: Codable, Identifiable {
    let rank: Int
    let barberId: String
    let barberName: String
    let barberShopName: String?
    let barberPhotoUrl: String?
    let barberSpecialties: [String]?
    let score: Double
    let sentiment: String
    let ratedAt: Date

    var id: String { barberId }

    enum CodingKeys: String, CodingKey {
        case rank
        case barberId = "barber_id"
        case barberName = "barber_name"
        case barberShopName = "barber_shop_name"
        case barberPhotoUrl = "barber_photo_url"
        case barberSpecialties = "barber_specialties"
        case score, sentiment
        case ratedAt = "rated_at"
    }
}

struct FeedRow: Codable, Identifiable {
    let ratingId: String
    let userId: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let barberId: String
    let barberName: String
    let barberShopName: String?
    let barberPhotoUrl: String?
    let score: Double
    let sentiment: String
    let review: String?
    let tags: [String]?
    let photos: [String]?
    let ratedAt: Date

    var id: String { ratingId }

    enum CodingKeys: String, CodingKey {
        case ratingId = "rating_id"
        case userId = "user_id"
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case barberId = "barber_id"
        case barberName = "barber_name"
        case barberShopName = "barber_shop_name"
        case barberPhotoUrl = "barber_photo_url"
        case score, sentiment, review, tags, photos
        case ratedAt = "rated_at"
    }
}

struct BarberStats: Codable {
    let totalRatings: Int
    let avgScore: Double?
    let friendsAvgScore: Double?
    let userScore: Double?
    let topTags: [String]?

    enum CodingKeys: String, CodingKey {
        case totalRatings = "total_ratings"
        case avgScore = "avg_score"
        case friendsAvgScore = "friends_avg_score"
        case userScore = "user_score"
        case topTags = "top_tags"
    }
}

struct AuthUser {
    let id: String
    let email: String?
    let accessToken: String
}

struct BarberReview: Codable, Identifiable {
    let id: String
    let userId: String
    let barberId: String
    let score: Double
    let sentiment: String
    let review: String?
    let tags: [String]?
    let createdAt: Date
    let profiles: ReviewProfile?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case barberId = "barber_id"
        case score, sentiment, review, tags
        case createdAt = "created_at"
        case profiles
    }
}

struct ReviewProfile: Codable {
    let username: String?
    let displayName: String?
    let avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
    }
}

struct WishlistRow: Codable {
    let barbers: Barber?
}

struct BarberFollowRow: Codable {
    let barbers: Barber?
}

private struct EmptyResponse: Codable {}

// MARK: - Combined Profile DTO

struct ProfileData: Codable {
    let profile: UserProfile
    let rankings: [RankedBarber]
    let wishlist: [Barber]
    let taste: [TasteEntry]
    let followerCount: Int
    let followingCount: Int

    enum CodingKeys: String, CodingKey {
        case profile, rankings, wishlist, taste
        case followerCount = "follower_count"
        case followingCount = "following_count"
    }
}

// MARK: - Auth DTOs

struct AuthResponse: Codable {
    let accessToken: String
    let refreshToken: String
    let user: AuthResponseUser

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case user
    }
}

struct AuthResponseUser: Codable {
    let id: String
    let email: String?
}

struct UserResponse: Codable {
    let id: String
    let email: String?
}
