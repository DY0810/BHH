import SwiftUI
import MapKit

struct MapTabView: View {
    @State private var viewModel = MapViewModel()
    @State private var stats: [String: BarberStats] = [:]
    @State private var toast: BHHToast?

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(position: $viewModel.cameraPosition, selection: $viewModel.selectedBarber) {
                ForEach(viewModel.barbers) { barber in
                    Annotation(barber.name, coordinate: barber.coordinate) {
                        BarberMapPin(isSelected: viewModel.selectedBarber?.id == barber.id)
                            .accessibilityLabel("\(barber.name) at \(barber.shopName)")
                    }
                    .tag(barber)
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .mapControls {
                MapCompass()
                MapUserLocationButton()
            }
            .ignoresSafeArea(edges: .top)

            if viewModel.isLoading {
                ProgressView()
                    .tint(BHHTheme.Colors.textPrimary)
                    .scaleEffect(1.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(BHHTheme.Colors.backgroundPrimary.opacity(0.3))
            } else if viewModel.barbers.isEmpty {
                VStack(spacing: BHHTheme.Spacing.md) {
                    Image(systemName: viewModel.error != nil ? "wifi.slash" : "map")
                        .font(.system(size: 36))
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                    Text(viewModel.error ?? "No barbers found nearby")
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                    BHHButton(title: "Retry", style: .secondary) {
                        Task { await viewModel.loadBarbers() }
                    }
                    .frame(width: 120)
                }
                .padding(BHHTheme.Spacing.xl)
                .background(BHHTheme.Colors.backgroundPrimary)
                .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
                .overlay(
                    RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                        .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
                )
            }

            // Bottom card overlay
            if let barber = viewModel.selectedBarber {
                mapBarberCard(barber)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .navigationTitle("Nearby")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadBarbers()
        }
        .onChange(of: viewModel.selectedBarber) { _, newBarber in
            guard let barber = newBarber else { return }
            BHHHaptics.lightTap()
            guard stats[barber.id] == nil else { return }
            Task {
                do {
                    let userId = SupabaseService.shared.currentUser?.id
                    let s = try await SupabaseService.shared.fetchBarberStats(barberId: barber.id, userId: userId)
                    stats[barber.id] = s
                } catch {
                    toast = BHHToast(text: "Couldn't load barber details.", style: .error)
                }
            }
        }
        .bhhToast(item: $toast)
    }

    private func mapBarberCard(_ barber: Barber) -> some View {
        VStack(spacing: 0) {
            // Drag indicator
            RoundedRectangle(cornerRadius: 3)
                .fill(BHHTheme.Colors.textTertiary)
                .frame(width: 40, height: 5)
                .padding(.top, BHHTheme.Spacing.sm)

            VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                // Barber info
                HStack(spacing: BHHTheme.Spacing.md) {
                    AvatarView(url: barber.photoURL, size: BHHTheme.AvatarSize.lg)

                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
                        Text(barber.name)
                            .font(BHHTheme.Typography.headline)
                        Text(barber.shopName)
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)

                        HStack(spacing: BHHTheme.Spacing.sm) {
                            if let dist = viewModel.distanceTo(barber) {
                                Text(String(format: "%.1f mi", dist))
                                    .font(BHHTheme.Typography.caption)
                                    .foregroundStyle(BHHTheme.Colors.textSecondary)
                            }
                        }
                    }

                    Spacer()

                    if let avgScore = stats[barber.id]?.avgScore {
                        ScoreBadge(score: avgScore)
                    }
                }

                // Specialties
                HStack(spacing: BHHTheme.Spacing.sm) {
                    ForEach(barber.specialties.prefix(3), id: \.self) { spec in
                        Text(spec)
                            .font(BHHTheme.Typography.caption2)
                            .padding(.horizontal, BHHTheme.Spacing.sm)
                            .padding(.vertical, BHHTheme.Spacing.xs)
                            .background(BHHTheme.Colors.backgroundSecondary)
                            .clipShape(Capsule())
                    }
                }

                // Action buttons
                HStack(spacing: BHHTheme.Spacing.md) {
                    NavigationLink(value: barber) {
                        Text("View Profile")
                            .font(BHHTheme.Typography.headline)
                            .foregroundStyle(BHHTheme.Colors.textOnDark)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, BHHTheme.Spacing.md + 2)
                            .background(BHHTheme.Colors.ctaPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.sm))
                    }
                    .buttonStyle(.plain)

                    if let phone = barber.phone {
                        ActionButton(icon: "phone.fill", label: "Call \(barber.name)") {
                            if let url = URL(string: "tel:\(phone)") {
                                UIApplication.shared.open(url)
                            }
                        }
                    }

                    ActionButton(icon: "location.fill", label: "Directions") {
                        let coords = "\(barber.latitude),\(barber.longitude)"
                        if let url = URL(string: "maps://?daddr=\(coords)") {
                            UIApplication.shared.open(url)
                        }
                    }

                    ActionButton(icon: "square.and.arrow.up", label: "Share \(barber.name)") {
                        let text = "\(barber.name) at \(barber.shopName) - \(barber.address), \(barber.city)"
                        let av = UIActivityViewController(activityItems: [text], applicationActivities: nil)
                        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                           let root = scene.windows.first?.rootViewController {
                            root.present(av, animated: true)
                        }
                    }
                }
            }
            .padding(BHHTheme.Spacing.lg)
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.lg))
        .padding(.horizontal, BHHTheme.Spacing.md)
        .padding(.bottom, BHHTheme.Spacing.md)
    }
}

// MARK: - Map Pin

struct BarberMapPin: View {
    let isSelected: Bool

    var body: some View {
        Image(systemName: "scissors")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(isSelected ? BHHTheme.Colors.textOnDark : BHHTheme.Colors.textPrimary)
            .frame(width: 40, height: 40)
            .background(isSelected ? BHHTheme.Colors.ctaPrimary : BHHTheme.Colors.backgroundPrimary)
            .clipShape(Circle())
            .overlay(
                Circle().strokeBorder(isSelected ? .clear : BHHTheme.Colors.border, lineWidth: 0.5)
            )
            .scaleEffect(isSelected ? 1.15 : 1.0)
            .animation(.spring(duration: 0.2), value: isSelected)
    }
}

#Preview {
    NavigationStack {
        MapTabView()
    }
}
