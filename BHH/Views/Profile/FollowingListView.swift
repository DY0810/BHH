import SwiftUI

struct FollowingListView: View {
    @State private var barbers: [Barber] = []
    @State private var isLoading = true
    @State private var error: String?

    private let service = SupabaseService.shared

    var body: some View {
        ScrollView {
            if isLoading {
                VStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(0..<4, id: \.self) { _ in
                        BarberRowSkeleton()
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
                .padding(.top, BHHTheme.Spacing.lg)
            } else if barbers.isEmpty {
                emptyState
            } else {
                LazyVStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(barbers) { barber in
                        NavigationLink(value: barber) {
                            BarberRowView(barber: barber)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                unfollowBarber(barber)
                            } label: {
                                Label("Unfollow", systemImage: "person.badge.minus")
                            }
                        }
                    }
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
                .padding(.top, BHHTheme.Spacing.lg)
            }
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationTitle("Following")
        .task {
            await loadBarbers()
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: BHHTheme.Spacing.md) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 48))
                .foregroundStyle(BHHTheme.Colors.textTertiary)

            Text("You're not following any barbers yet")
                .font(BHHTheme.Typography.body)
                .foregroundStyle(BHHTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)

            Text("Follow barbers to keep up with their work")
                .font(BHHTheme.Typography.caption)
                .foregroundStyle(BHHTheme.Colors.textTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, BHHTheme.Spacing.xxxl)
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }

    // MARK: - Actions

    private func loadBarbers() async {
        isLoading = true
        do {
            barbers = try await service.fetchFollowedBarbers()
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    private func unfollowBarber(_ barber: Barber) {
        Task {
            do {
                try await service.unfollowBarber(barberId: barber.id)
                withAnimation {
                    barbers.removeAll { $0.id == barber.id }
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

#Preview {
    NavigationStack {
        FollowingListView()
    }
}
