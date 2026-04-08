import SwiftUI

/// Two-step rating flow: Score -> Details
struct RatingFlowView: View {
    let barber: Barber
    @Bindable var viewModel: RatingViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var step: RatingStep = .score

    enum RatingStep {
        case score    // Direct numeric input
        case details  // Tags + review
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progressBar

                switch step {
                case .score:
                    scoreStep
                case .details:
                    detailsStep
                }
            }
            .background(BHHTheme.Colors.backgroundPrimary)
            .navigationTitle("Rate \(barber.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }
            }
            .onAppear {
                viewModel.startRating(barber: barber)
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - Progress Bar

    private var progressBar: some View {
        GeometryReader { geo in
            let progress: CGFloat = switch step {
            case .score: 0.5
            case .details: 1.0
            }

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(BHHTheme.Colors.backgroundSecondary)
                Capsule()
                    .fill(BHHTheme.Colors.ctaPrimary)
                    .frame(width: geo.size.width * progress)
                    .animation(.spring(duration: 0.3), value: progress)
            }
        }
        .frame(height: 4)
    }

    // MARK: - Step 1: Score

    private var scoreStep: some View {
        VStack(spacing: BHHTheme.Spacing.xxl) {
            Spacer()

            VStack(spacing: BHHTheme.Spacing.md) {
                AvatarView(url: barber.photoURL, size: BHHTheme.AvatarSize.xl)

                Text("How was your cut with \(barber.name)?")
                    .font(BHHTheme.Typography.title)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, BHHTheme.Spacing.xl)
            }

            VStack(spacing: BHHTheme.Spacing.md) {
                Text(String(format: "%.1f", viewModel.selectedScore))
                    .font(.system(size: 72, weight: .bold))
                    .foregroundStyle(BHHTheme.Colors.textPrimary)

                Text(scoreLabel)
                    .font(BHHTheme.Typography.headline)
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }

            VStack(spacing: BHHTheme.Spacing.sm) {
                Slider(value: $viewModel.selectedScore, in: 0...10, step: 0.5)
                    .tint(BHHTheme.Colors.ctaPrimary)
                    .padding(.horizontal, BHHTheme.Spacing.xl)

                HStack {
                    Text("0")
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                    Spacer()
                    Text("10")
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.textTertiary)
                }
                .padding(.horizontal, BHHTheme.Spacing.xl)
            }

            BHHButton(title: "Next", style: .primary) {
                BHHHaptics.tap()
                withAnimation(.spring(duration: 0.3)) {
                    step = .details
                }
            }
            .padding(.horizontal, BHHTheme.Spacing.xl)

            Spacer()
        }
    }

    private var scoreLabel: String {
        switch viewModel.selectedScore {
        case ..<2.0: return "Terrible"
        case ..<4.0: return "Poor"
        case ..<6.0: return "Average"
        case ..<8.0: return "Good"
        case ..<9.5: return "Great"
        default: return "Perfect"
        }
    }

    // MARK: - Step 2: Details

    private var detailsStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.xxl) {
                // Tags
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.md) {
                    Text("What stood out?")
                        .font(BHHTheme.Typography.title)

                    FlowLayout(spacing: BHHTheme.Spacing.sm) {
                        ForEach(BarberTag.allCases, id: \.self) { tag in
                            Button {
                                BHHHaptics.lightTap()
                                if viewModel.selectedTags.contains(tag.rawValue) {
                                    viewModel.selectedTags.remove(tag.rawValue)
                                } else {
                                    viewModel.selectedTags.insert(tag.rawValue)
                                }
                            } label: {
                                Text(tag.rawValue)
                                    .glassChip(isSelected: viewModel.selectedTags.contains(tag.rawValue))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Review text
                VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
                    Text("Add a review (optional)")
                        .font(BHHTheme.Typography.title)

                    TextEditor(text: $viewModel.reviewText)
                        .font(BHHTheme.Typography.body)
                        .frame(minHeight: 100)
                        .scrollContentBackground(.hidden)
                        .glassInputField()
                }

                // Error
                if let error = viewModel.error {
                    Text(error)
                        .font(BHHTheme.Typography.caption)
                        .foregroundStyle(BHHTheme.Colors.destructive)
                }

                // Submit
                BHHButton(title: viewModel.isSubmitting ? "Submitting..." : "Submit Rating", style: .primary) {
                    Task {
                        await viewModel.submitRating(barberId: barber.id)
                        if viewModel.error == nil {
                            BHHHaptics.success()
                            dismiss()
                        } else {
                            BHHHaptics.error()
                        }
                    }
                }
                .disabled(viewModel.isSubmitting)
                .padding(.top, BHHTheme.Spacing.md)
            }
            .padding(BHHTheme.Spacing.lg)
        }
    }
}

// MARK: - Flow Layout (for wrapping tags)

struct FlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = computeLayout(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = computeLayout(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private func computeLayout(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth, currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }

        return (CGSize(width: maxWidth, height: currentY + lineHeight), positions)
    }
}

#Preview {
    RatingFlowView(barber: Barber.samples[0], viewModel: RatingViewModel())
}
