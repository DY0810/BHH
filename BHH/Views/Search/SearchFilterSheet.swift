import SwiftUI

struct SearchFilterSheet: View {
    @Binding var filters: SearchFilters
    let allSpecialties: [String]
    @Environment(\.dismiss) private var dismiss

    // Local copies so user can cancel without affecting live filters
    @State private var draft: SearchFilters

    init(filters: Binding<SearchFilters>, allSpecialties: [String]) {
        _filters = filters
        self.allSpecialties = allSpecialties
        _draft = State(initialValue: filters.wrappedValue)
    }

    // MARK: - Toggles for "Any" state

    private var distanceEnabled: Binding<Bool> {
        Binding(
            get: { draft.maxDistance != nil },
            set: { enabled in
                draft.maxDistance = enabled ? 10 : nil
            }
        )
    }

    private var ratingEnabled: Binding<Bool> {
        Binding(
            get: { draft.minRating != nil },
            set: { enabled in
                draft.minRating = enabled ? 5 : nil
            }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.xxl) {
                    distanceSection
                    ratingSection
                    specialtiesSection
                    sortSection
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)
                .padding(.top, BHHTheme.Spacing.lg)
                .padding(.bottom, BHHTheme.Spacing.xxxl + 60) // room for apply button
            }
            .background(BHHTheme.Colors.backgroundSecondary)
            .safeAreaInset(edge: .bottom) {
                applyButton
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        BHHHaptics.lightTap()
                        draft = SearchFilters()
                    }
                    .font(BHHTheme.Typography.subheadline)
                    .foregroundStyle(BHHTheme.Colors.link)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        filters = draft
                        dismiss()
                    }
                    .font(BHHTheme.Typography.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                }
            }
        }
    }

    // MARK: - Distance Section

    private var distanceSection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            sectionHeader(
                title: "Distance",
                subtitle: draft.maxDistance.map { "Within \(Int($0)) mi" } ?? "Any distance"
            )

            Toggle("Limit distance", isOn: distanceEnabled)
                .font(BHHTheme.Typography.body)
                .foregroundStyle(BHHTheme.Colors.textPrimary)
                .tint(BHHTheme.Colors.ctaPrimary)

            if let maxDist = draft.maxDistance {
                Slider(
                    value: Binding(
                        get: { maxDist },
                        set: { draft.maxDistance = $0 }
                    ),
                    in: 1...25,
                    step: 1
                )
                .tint(BHHTheme.Colors.ctaPrimary)
            }
        }
        .sectionCard()
    }

    // MARK: - Rating Section

    private var ratingSection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            sectionHeader(
                title: "Minimum Rating",
                subtitle: draft.minRating.map { String(format: "%.1f+", $0) } ?? "Any rating"
            )

            Toggle("Limit rating", isOn: ratingEnabled)
                .font(BHHTheme.Typography.body)
                .foregroundStyle(BHHTheme.Colors.textPrimary)
                .tint(BHHTheme.Colors.ctaPrimary)

            if let minRat = draft.minRating {
                Slider(
                    value: Binding(
                        get: { minRat },
                        set: { draft.minRating = $0 }
                    ),
                    in: 0...10,
                    step: 0.5
                )
                .tint(BHHTheme.Colors.ctaPrimary)
            }
        }
        .sectionCard()
    }

    // MARK: - Specialties Section

    private var specialtiesSection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            sectionHeader(
                title: "Specialties",
                subtitle: draft.specialties.isEmpty
                    ? "All specialties"
                    : "\(draft.specialties.count) selected"
            )

            FlowLayout(spacing: BHHTheme.Spacing.sm) {
                ForEach(allSpecialties, id: \.self) { specialty in
                    let isSelected = draft.specialties.contains(specialty)
                    Button {
                        BHHHaptics.select()
                        if isSelected {
                            draft.specialties.remove(specialty)
                        } else {
                            draft.specialties.insert(specialty)
                        }
                    } label: {
                        Text(specialty)
                            .pillChip(isSelected: isSelected)
                    }
                    .pressAnimation()
                }
            }
        }
        .sectionCard()
    }

    // MARK: - Sort Section

    private var sortSection: some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
            sectionHeader(title: "Sort By", subtitle: draft.sortBy.rawValue)

            Picker("Sort by", selection: $draft.sortBy) {
                ForEach(SortOption.allCases, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
        .sectionCard()
    }

    // MARK: - Apply Button

    private var applyButton: some View {
        VStack(spacing: 0) {
            Divider()
            BHHButton(title: "Apply Filters", style: .primary) {
                filters = draft
                dismiss()
            }
            .padding(.horizontal, BHHTheme.Spacing.lg)
            .padding(.vertical, BHHTheme.Spacing.md)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
    }

    // MARK: - Helpers

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: BHHTheme.Spacing.xs) {
            Text(title)
                .font(BHHTheme.Typography.headline)
                .foregroundStyle(BHHTheme.Colors.textPrimary)
            Text(subtitle)
                .font(BHHTheme.Typography.caption)
                .foregroundStyle(BHHTheme.Colors.textSecondary)
        }
    }
}

// MARK: - Section Card Modifier

private extension View {
    func sectionCard() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(BHHTheme.Spacing.lg)
            .background(BHHTheme.Colors.backgroundPrimary)
            .clipShape(RoundedRectangle(cornerRadius: BHHTheme.Radius.md))
            .overlay(
                RoundedRectangle(cornerRadius: BHHTheme.Radius.md)
                    .strokeBorder(BHHTheme.Colors.border, lineWidth: 0.5)
            )
    }
}

#Preview {
    SearchFilterSheet(
        filters: .constant(SearchFilters()),
        allSpecialties: ["Fades", "Lineups", "Beards", "Classic", "Textured", "Color", "Kids"]
    )
}
