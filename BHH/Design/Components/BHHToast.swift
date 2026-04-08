import SwiftUI

/// Lightweight toast banner that slides in from top, auto-dismisses after 3s.
/// Usage: attach `.bhhToast(item: $toastMessage)` to any view.
struct BHHToastView: View {
    let message: BHHToast

    var body: some View {
        HStack(spacing: BHHTheme.Spacing.sm) {
            Image(systemName: message.style.icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(message.style.iconColor)

            Text(message.text)
                .font(BHHTheme.Typography.caption)
                .fontWeight(.medium)
                .foregroundStyle(BHHTheme.Colors.textPrimary)
                .lineLimit(2)

            Spacer()
        }
        .padding(.horizontal, BHHTheme.Spacing.lg)
        .padding(.vertical, BHHTheme.Spacing.md)
        .background(.regularMaterial)
        .clipShape(Capsule())
        .padding(.horizontal, BHHTheme.Spacing.lg)
    }
}

struct BHHToast: Equatable {
    let text: String
    let style: Style

    enum Style {
        case error
        case success
        case info

        var icon: String {
            switch self {
            case .error: "exclamationmark.triangle.fill"
            case .success: "checkmark.circle.fill"
            case .info: "info.circle.fill"
            }
        }

        var iconColor: Color {
            switch self {
            case .error: BHHTheme.Colors.destructive
            case .success: BHHTheme.Colors.success
            case .info: BHHTheme.Colors.link
            }
        }
    }
}

// MARK: - View Modifier

extension View {
    /// Presents a toast banner at the top of the view. Set `item` to `nil` to dismiss.
    func bhhToast(item: Binding<BHHToast?>) -> some View {
        modifier(BHHToastModifier(toast: item))
    }
}

private struct BHHToastModifier: ViewModifier {
    @Binding var toast: BHHToast?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast {
                    BHHToastView(message: toast)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .task {
                            try? await Task.sleep(for: .seconds(3))
                            guard !Task.isCancelled else { return }
                            withAnimation(.spring(duration: 0.25)) {
                                self.toast = nil
                            }
                        }
                        .padding(.top, BHHTheme.Spacing.sm)
                }
            }
            .animation(.spring(duration: 0.3), value: toast != nil)
    }
}

#Preview("Toast Styles") {
    VStack(spacing: 16) {
        BHHToastView(message: BHHToast(text: "Something went wrong. Please try again.", style: .error))
        BHHToastView(message: BHHToast(text: "Profile updated!", style: .success))
        BHHToastView(message: BHHToast(text: "3 new barbers near you", style: .info))
    }
    .padding()
}
