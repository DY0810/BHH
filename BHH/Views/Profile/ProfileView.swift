import SwiftUI

struct ProfileView: View {
    @State private var selectedSegment = 0
    @State private var viewModel = ProfileViewModel()
    @State private var showEditProfile = false
    @State private var hasAppeared = false
    private let service = SupabaseService.shared

    var body: some View {
        ScrollView {
            VStack(spacing: BHHTheme.Spacing.xxl) {
                profileHeader
                statsRow
                tasteProfileCard

                // Segment control
                Picker("", selection: $selectedSegment) {
                    Text("Rated").tag(0)
                    Text("Want to Try").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, BHHTheme.Spacing.lg)

                // Content
                if viewModel.isLoading {
                    VStack(spacing: BHHTheme.Spacing.sm) {
                        ForEach(0..<3, id: \.self) { _ in
                            BarberRowSkeleton()
                        }
                    }
                    .padding(.horizontal, BHHTheme.Spacing.lg)
                } else if selectedSegment == 0 {
                    rankedList
                } else {
                    wishlistSection
                }
            }
            .padding(.top, BHHTheme.Spacing.lg)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationTitle("Profile")
        .task {
            withAnimation(.spring(duration: 0.35).delay(0.1)) { hasAppeared = true }
            await viewModel.load()
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showEditProfile = true
                } label: {
                    Image(systemName: "pencil")
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                }
                .accessibilityLabel("Edit profile")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                }
                .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $showEditProfile) {
            NavigationStack {
                EditProfileView(viewModel: viewModel)
            }
        }
    }

    // MARK: - Profile Header

    private var profileHeader: some View {
        VStack(spacing: BHHTheme.Spacing.md) {
            AvatarView(url: viewModel.profile?.avatarURL, size: BHHTheme.AvatarSize.xl)

            VStack(spacing: BHHTheme.Spacing.xs) {
                Text(viewModel.profile?.displayName ?? service.currentUser?.email?.components(separatedBy: "@").first?.capitalized ?? "User")
                    .font(BHHTheme.Typography.title)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)

                Text("@\(viewModel.profile?.username ?? "")")
                    .font(BHHTheme.Typography.caption)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)

                if viewModel.profile?.role == "barber" {
                    Text("Barber")
                        .font(BHHTheme.Typography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(BHHTheme.Colors.textOnAccent)
                        .padding(.horizontal, BHHTheme.Spacing.md)
                        .padding(.vertical, BHHTheme.Spacing.xs)
                        .background(BHHTheme.Colors.accent)
                        .clipShape(Capsule())
                }

                if let bio = viewModel.profile?.bio, !bio.isEmpty {
                    Text(bio)
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                }
            }
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }

    // MARK: - Stats

    private var statsRow: some View {
        HStack(spacing: 0) {
            statItem(value: "\(viewModel.rankings.count)", label: "Rated")
            Divider().frame(height: 30)
            NavigationLink {
                FollowingListView()
            } label: {
                statItem(value: "\(viewModel.followingCount)", label: "Following")
            }
            .buttonStyle(.plain)
            Divider().frame(height: 30)
            statItem(value: "\(viewModel.followerCount)", label: "Followers")
        }
        .padding(.vertical, BHHTheme.Spacing.md)
        .background(BHHTheme.Colors.backgroundPrimary)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
        )
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }

    private func statItem(value: String, label: String) -> some View {
        VStack(spacing: BHHTheme.Spacing.xs) {
            Text(value)
                .font(BHHTheme.Typography.score)
                .foregroundStyle(BHHTheme.Colors.textPrimary)
            Text(label)
                .font(BHHTheme.Typography.caption)
                .foregroundStyle(BHHTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Taste Profile

    private var tasteProfileCard: some View {
        BHHCard {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                HStack {
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                        Text("Your Taste Profile")
                            .font(BHHTheme.Typography.title)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                        Text("What you value most")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                }

                if viewModel.tasteEntries.isEmpty {
                    Text("Rate 3+ barbers to see your taste profile")
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, BHHTheme.Spacing.sm)
                } else {
                    VStack(spacing: BHHTheme.Spacing.sm) {
                        ForEach(viewModel.tasteEntries.prefix(5)) { entry in
                            tasteRow(entry: entry)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }

    private func tasteRow(entry: TasteEntry) -> some View {
        HStack(spacing: BHHTheme.Spacing.sm) {
            Text(entry.specialty)
                .font(BHHTheme.Typography.caption)
                .foregroundStyle(BHHTheme.Colors.textSecondary)
                .frame(width: 80, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(BHHTheme.Colors.backgroundSecondary)
                    Capsule()
                        .fill(BHHTheme.Colors.ctaPrimary)
                        .frame(width: hasAppeared ? geo.size.width * min(entry.avgScore / 10.0, 1.0) : 0)
                        .animation(.spring(duration: 0.6).delay(0.2), value: hasAppeared)
                }
            }
            .frame(height: 6)

            Text(String(format: "%.1f", entry.avgScore))
                .font(BHHTheme.Typography.caption)
                .foregroundStyle(BHHTheme.Colors.textPrimary)
                .frame(width: 30, alignment: .trailing)
        }
        .frame(height: 20)
    }

    // MARK: - Ranked List

    private var rankedList: some View {
        LazyVStack(spacing: BHHTheme.Spacing.sm) {
            ForEach(Array(viewModel.rankings.enumerated()), id: \.element.id) { index, ranked in
                NavigationLink(value: BarberNavID(id: ranked.barberId)) {
                BHHCard {
                    HStack(spacing: BHHTheme.Spacing.md) {
                        Text("#\(ranked.rank)")
                            .font(BHHTheme.Typography.score)
                            .foregroundStyle(ranked.rank <= 3 ? BHHTheme.Colors.accent : BHHTheme.Colors.textTertiary)
                            .frame(width: 36)

                        AvatarView(url: ranked.barberPhotoUrl.flatMap(URL.init(string:)), size: BHHTheme.AvatarSize.sm)

                        VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                            Text(ranked.barberName)
                                .font(BHHTheme.Typography.subheadline)
                            if let shopName = ranked.barberShopName {
                                Text(shopName)
                                    .font(BHHTheme.Typography.caption2)
                                    .foregroundStyle(BHHTheme.Colors.textSecondary)
                            }
                        }

                        Spacer()

                        ScoreBadge(score: ranked.score)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                }
                .buttonStyle(.plain)
                .staggeredAppear(index: index, isVisible: hasAppeared)
            }
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }

    // MARK: - Wishlist

    private var wishlistSection: some View {
        LazyVStack(spacing: BHHTheme.Spacing.sm) {
            ForEach(viewModel.wishlist) { barber in
                NavigationLink(value: barber) {
                BHHCard {
                    HStack(spacing: BHHTheme.Spacing.md) {
                        AvatarView(url: barber.photoURL, size: BHHTheme.AvatarSize.md)

                        VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                            Text(barber.name)
                                .font(BHHTheme.Typography.headline)
                            Text(barber.shopName)
                                .font(BHHTheme.Typography.caption)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                        }

                        Spacer()

                        Image(systemName: "bookmark.fill")
                            .foregroundStyle(BHHTheme.Colors.accent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }
}

#Preview {
    NavigationStack {
        ProfileView()
    }
}
