import SwiftUI
import PhotosUI

struct BarberDetailView: View {
    let barber: Barber
    @State private var showRatingFlow = false
    @State private var ratingViewModel = RatingViewModel()
    @State private var stats: BarberStats?
    @State private var reviews: [BarberReview] = []
    @State private var isLoadingStats = false
    @State private var isOnWishlist = false
    @State private var isFollowing = false
    @State private var toast: BHHToast?

    // Photo gallery state
    @State private var photos: [BarberPhoto] = []
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isUploadingPhoto = false
    @State private var selectedPhotoForViewer: BarberPhoto?

    private let service = SupabaseService.shared

    var body: some View {
        ScrollView {
            VStack(spacing: BHHTheme.Spacing.xxl) {
                heroSection
                if !photos.isEmpty || service.isAuthenticated {
                    photoGallerySection
                }
                dualScoreSection
                actionButtonsRow
                specialtiesSection
                infoCard
                reviewsSection
            }
            .padding(.bottom, BHHTheme.Spacing.xxxl + BHHTheme.Spacing.xxl)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationTitle(barber.shopName)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            bottomCTA
        }
        .sheet(isPresented: $showRatingFlow, onDismiss: {
            Task { await loadData() }
        }) {
            RatingFlowView(barber: barber, viewModel: ratingViewModel)
        }
        .sheet(item: $selectedPhotoForViewer) { photo in
            PhotoViewerSheet(photos: photos, selected: photo)
        }
        .onChange(of: selectedPhotoItem) { _, newValue in
            if let newValue { uploadBarberPhoto(newValue) }
        }
        .task(id: barber.id) {
            stats = nil
            reviews = []
            isOnWishlist = false
            isFollowing = false
            await loadData()
        }
        .bhhToast(item: $toast)
    }

    private func loadData() async {
        isLoadingStats = true
        defer { isLoadingStats = false }

        let userId = service.currentUser?.id

        async let statsResult: BarberStats? = {
            do {
                return try await service.fetchBarberStats(barberId: barber.id, userId: userId)
            } catch { return nil }
        }()
        async let reviewsResult: [BarberReview] = {
            do {
                return try await service.fetchBarberReviews(barberId: barber.id)
            } catch { return [] }
        }()
        async let photosResult: [BarberPhoto] = {
            do {
                return try await service.fetchBarberPhotos(barberId: barber.id)
            } catch { return [] }
        }()

        stats = await statsResult
        reviews = await reviewsResult
        photos = await photosResult

        if let userId {
            isOnWishlist = await service.isOnWishlist(userId: userId, barberId: barber.id)
            isFollowing = await service.isFollowing(barberId: barber.id)
        }
    }

    // MARK: - Hero

    private var heroSection: some View {
        VStack(spacing: BHHTheme.Spacing.sm) {
            AvatarView(url: barber.photoURL, size: BHHTheme.AvatarSize.lg)

            Text(barber.name)
                .font(BHHTheme.Typography.title)
                .foregroundStyle(BHHTheme.Colors.textPrimary)

            HStack(spacing: BHHTheme.Spacing.sm) {
                Text(barber.shopName)
                    .font(BHHTheme.Typography.subheadline)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)

                if let totalRatings = stats?.totalRatings, totalRatings > 0 {
                    Text("·")
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                    Text("\(totalRatings) rating\(totalRatings == 1 ? "" : "s")")
                        .font(BHHTheme.Typography.subheadline)
                        .foregroundStyle(BHHTheme.Colors.link)
                }
            }

            if let bio = barber.bio {
                Text(bio)
                    .font(BHHTheme.Typography.body)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, BHHTheme.Spacing.xxl)
            }
        }
        .padding(.top, BHHTheme.Spacing.md)
    }

    // MARK: - Dual Scores

    private var dualScoreSection: some View {
        HStack(spacing: BHHTheme.Spacing.md) {
            // Left card: always show avg score (or placeholder)
            if let avgScore = stats?.avgScore {
                scoreCard(label: "Avg Score", score: avgScore, icon: "chart.bar.fill")
            } else {
                scorePlaceholderCard(label: "Avg Score", icon: "chart.bar.fill")
            }

            // Right card: user's own score if rated, otherwise friends' avg
            if let userScore = stats?.userScore {
                scoreCard(label: "Your Score", score: userScore, icon: "person.fill")
            } else if let friendsAvg = stats?.friendsAvgScore {
                scoreCard(label: "Friends'", score: friendsAvg, icon: "person.2.fill")
            } else {
                scorePlaceholderCard(label: "Your Score", icon: "person.fill")
            }
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }

    private func scoreCard(label: String, score: Double, icon: String) -> some View {
        VStack(spacing: BHHTheme.Spacing.xs) {
            Text(String(format: "%.1f", score))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(BHHTheme.Colors.textPrimary)

            HStack(spacing: BHHTheme.Spacing.xs) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(BHHTheme.Colors.textTertiary)
                Text(label)
                    .font(BHHTheme.Typography.caption2)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
        }
        .glassScoreCard()
    }

    private func scorePlaceholderCard(label: String, icon: String) -> some View {
        VStack(spacing: BHHTheme.Spacing.xs) {
            if isLoadingStats {
                ShimmerView(width: 60, height: 32, cornerRadius: BHHTheme.Radius.sm)
            } else {
                Text("--")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(BHHTheme.Colors.textTertiary)
            }

            HStack(spacing: BHHTheme.Spacing.xs) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(BHHTheme.Colors.textTertiary)
                Text(label)
                    .font(BHHTheme.Typography.caption2)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
        }
        .glassScoreCard()
    }

    // MARK: - Specialties

    private var specialtiesSection: some View {
        let tags = stats?.topTags ?? barber.specialties
        return VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                Text("Specialties")
                    .font(BHHTheme.Typography.title)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                Text("Areas of expertise")
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(tags, id: \.self) { specialty in
                        Text(specialty)
                            .font(BHHTheme.Typography.caption)
                            .fontWeight(.medium)
                            .padding(.horizontal, BHHTheme.Spacing.md)
                            .padding(.vertical, BHHTheme.Spacing.sm)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                            .background(BHHTheme.Colors.accentLight)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
            }
        }
    }

    // MARK: - Action Buttons

    private var actionButtonsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BHHTheme.Spacing.lg) {
                if let phone = barber.phone {
                    labeledActionButton(icon: "phone.fill", label: "Call") {
                        if let url = URL(string: "tel:\(phone)") {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                if let instagram = barber.instagram {
                    labeledActionButton(icon: "camera.fill", label: "Instagram") {
                        let handle = instagram.replacingOccurrences(of: "@", with: "")
                        if let url = URL(string: "https://instagram.com/\(handle)") {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                labeledActionButton(icon: "location.fill", label: "Directions") {
                    let coords = "\(barber.latitude),\(barber.longitude)"
                    if let url = URL(string: "maps://?daddr=\(coords)") {
                        UIApplication.shared.open(url)
                    }
                }
                labeledActionButton(icon: "square.and.arrow.up", label: "Share") {
                    let text = "\(barber.name) at \(barber.shopName) - \(barber.address), \(barber.city)"
                    let av = UIActivityViewController(activityItems: [text], applicationActivities: nil)
                    if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                       let root = scene.windows.first?.rootViewController {
                        root.present(av, animated: true)
                    }
                }
                labeledActionButton(
                    icon: isOnWishlist ? "bookmark.fill" : "bookmark",
                    label: isOnWishlist ? "Saved" : "Save",
                    isActive: isOnWishlist
                ) {
                    toggleWishlist()
                }
                labeledActionButton(
                    icon: isFollowing ? "bell.fill" : "bell",
                    label: isFollowing ? "Following" : "Follow",
                    isActive: isFollowing
                ) {
                    toggleFollow()
                }
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)
        }
    }

    private func labeledActionButton(icon: String, label: String, isActive: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            BHHHaptics.lightTap()
            action()
        } label: {
            VStack(spacing: BHHTheme.Spacing.xs) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isActive ? BHHTheme.Colors.accent : BHHTheme.Colors.textPrimary)
                    .frame(width: BHHTheme.IconSize.xl, height: BHHTheme.IconSize.xl)
                    .background(BHHTheme.Colors.backgroundPrimary)
                    .clipShape(Circle())
                    .overlay(
                        Circle().strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
                    )

                Text(label)
                    .font(BHHTheme.Typography.caption2)
                    .foregroundStyle(isActive ? BHHTheme.Colors.accent : BHHTheme.Colors.textSecondary)
            }
        }
        .pressAnimation()
        .accessibilityLabel(label)
    }

    private func toggleWishlist() {
        guard let userId = service.currentUser?.id else { return }
        BHHHaptics.lightTap()
        Task {
            do {
                if isOnWishlist {
                    try await service.removeFromWishlist(userId: userId, barberId: barber.id)
                } else {
                    try await service.addToWishlist(userId: userId, barberId: barber.id)
                }
                withAnimation(.spring(duration: 0.2)) {
                    isOnWishlist.toggle()
                }
            } catch {
                toast = BHHToast(text: "Couldn't update wishlist. Try again.", style: .error)
            }
        }
    }

    private func toggleFollow() {
        BHHHaptics.lightTap()
        Task {
            do {
                if isFollowing {
                    try await service.unfollowBarber(barberId: barber.id)
                } else {
                    try await service.followBarber(barberId: barber.id)
                }
                withAnimation(.spring(duration: 0.2)) {
                    isFollowing.toggle()
                }
            } catch {
                toast = BHHToast(text: "Couldn't update follow status. Try again.", style: .error)
            }
        }
    }

    // MARK: - Info Card

    private var infoCard: some View {
        BHHCard {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                infoRow(icon: "mappin.circle.fill", label: "Address", value: "\(barber.address), \(barber.city)")
                Divider()
                if let phone = barber.phone {
                    infoRow(icon: "phone.circle.fill", label: "Phone", value: phone)
                    Divider()
                }
                if let instagram = barber.instagram {
                    infoRow(icon: "camera.circle.fill", label: "Instagram", value: instagram)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }

    private func infoRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: BHHTheme.Spacing.md) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(BHHTheme.Colors.textPrimary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                Text(label)
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.textTertiary)
                Text(value)
                    .font(BHHTheme.Typography.body)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
            }
        }
    }

    // MARK: - Reviews

    private var reviewsSection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                    Text("Reviews")
                        .font(BHHTheme.Typography.title)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                    Text("What people are saying")
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }
                Spacer()
                Text("\(stats?.totalRatings ?? reviews.count) reviews")
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.link)
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)

            if reviews.isEmpty && !isLoadingStats {
                VStack(spacing: BHHTheme.Spacing.md) {
                    Image(systemName: "text.bubble")
                        .font(.largeTitle)
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                    Text("No reviews yet. Be the first!")
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, BHHTheme.Spacing.xl)
                .padding(.horizontal, BHHTheme.Spacing.lg)
            } else {
                LazyVStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(reviews) { review in
                        reviewCard(review)
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
            }
        }
    }

    private func reviewCard(_ review: BarberReview) -> some View {
        BHHCard {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
                HStack {
                    AvatarView(
                        url: review.profiles?.avatarUrl.flatMap { URL(string: $0) },
                        size: BHHTheme.AvatarSize.sm
                    )
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                        Text(review.profiles?.displayName ?? review.profiles?.username ?? "User")
                            .font(BHHTheme.Typography.subheadline)
                        Text(review.createdAt.timeAgoDisplay)
                            .font(BHHTheme.Typography.caption2)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                    }
                    Spacer()
                    ScoreBadge(score: review.score)
                }

                if let text = review.review, !text.isEmpty {
                    Text(text)
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                }

                if let tags = review.tags, !tags.isEmpty {
                    HStack(spacing: BHHTheme.Spacing.sm) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(BHHTheme.Typography.caption2)
                                .padding(.horizontal, BHHTheme.Spacing.sm)
                                .padding(.vertical, BHHTheme.Spacing.xs)
                                .background(BHHTheme.Colors.backgroundSecondary)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Photo Gallery

    private var photoGallerySection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                Text("Photos")
                    .font(BHHTheme.Typography.title)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                Text("\(photos.count) photo\(photos.count == 1 ? "" : "s")")
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(photos) { photo in
                        Button {
                            selectedPhotoForViewer = photo
                        } label: {
                            AsyncImage(url: URL(string: photo.photoUrl)) { phase in
                                switch phase {
                                case .success(let image):
                                    image
                                        .resizable()
                                        .scaledToFill()
                                case .failure:
                                    Image(systemName: "photo")
                                        .font(.title2)
                                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                                default:
                                    ProgressView()
                                }
                            }
                            .frame(width: 120, height: 120)
                            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
                            .overlay(
                                RoundedRectangle(cornerRadius: BHHTheme.Radius.sm)
                                    .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
                            )
                        }
                    }

                    // Add Photo button
                    if service.isAuthenticated {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            VStack(spacing: BHHTheme.Spacing.sm) {
                                if isUploadingPhoto {
                                    ProgressView()
                                } else {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                                }
                                Text("Add Photo")
                                    .font(BHHTheme.Typography.caption2)
                                    .foregroundStyle(BHHTheme.Colors.textSecondary)
                            }
                            .frame(width: 120, height: 120)
                            .background(BHHTheme.Colors.backgroundPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
                            .overlay(
                                RoundedRectangle(cornerRadius: BHHTheme.Radius.sm)
                                    .strokeBorder(BHHTheme.Colors.border, style: StrokeStyle(lineWidth: 0.5, dash: [6]))
                            )
                        }
                        .disabled(isUploadingPhoto)
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
            }
        }
    }

    private func uploadBarberPhoto(_ item: PhotosPickerItem) {
        isUploadingPhoto = true
        Task {
            defer {
                isUploadingPhoto = false
                selectedPhotoItem = nil
            }
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                toast = BHHToast(text: "Couldn't load image.", style: .error)
                return
            }
            // Compress to JPEG (same pattern as EditProfileView)
            guard let uiImage = UIImage(data: data),
                  let jpeg = uiImage.jpegData(compressionQuality: 0.8) else {
                toast = BHHToast(text: "Couldn't process image.", style: .error)
                return
            }
            do {
                let photo = try await service.uploadBarberPhoto(barberId: barber.id, imageData: jpeg)
                withAnimation(.spring(duration: 0.3)) {
                    photos.insert(photo, at: 0)
                }
                BHHHaptics.success()
            } catch {
                toast = BHHToast(text: "Couldn't upload photo. Please try again.", style: .error)
            }
        }
    }

    // MARK: - Bottom CTA (black, matching reference's "Book now" style)

    private var bottomCTA: some View {
        BHHButton(title: "Rate This Barber", style: .primary) {
            showRatingFlow = true
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
        .padding(.vertical, BHHTheme.Spacing.md)
        .background(.regularMaterial)
    }
}

// MARK: - Photo Viewer Sheet

private struct PhotoViewerSheet: View {
    let photos: [BarberPhoto]
    let selected: BarberPhoto
    @Environment(\.dismiss) private var dismiss
    @State private var currentIndex: Int = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            TabView(selection: $currentIndex) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    AsyncImage(url: URL(string: photo.photoUrl)) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                        case .failure:
                            VStack(spacing: BHHTheme.Spacing.md) {
                                Image(systemName: "photo")
                                    .font(.largeTitle)
                                    .foregroundStyle(.white.opacity(0.5))
                                Text("Failed to load photo")
                                    .font(BHHTheme.Typography.caption)
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        default:
                            ProgressView()
                                .tint(.white)
                        }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(BHHTheme.Spacing.lg)
            }
        }
        .onAppear {
            if let idx = photos.firstIndex(where: { $0.id == selected.id }) {
                currentIndex = idx
            }
        }
    }
}

// MARK: - Date Extension

extension Date {
    var timeAgoDisplay: String {
        let now = Date()
        let interval = now.timeIntervalSince(self)

        if interval < 60 {
            return "Just now"
        } else if interval < 3600 {
            let minutes = Int(interval / 60)
            return "\(minutes)m ago"
        } else if interval < 86400 {
            let hours = Int(interval / 3600)
            return "\(hours)h ago"
        } else if interval < 604800 {
            let days = Int(interval / 86400)
            return "\(days)d ago"
        } else {
            let weeks = Int(interval / 604800)
            return "\(weeks)w ago"
        }
    }
}

#Preview {
    NavigationStack {
        BarberDetailView(barber: Barber.samples[0])
    }
}
