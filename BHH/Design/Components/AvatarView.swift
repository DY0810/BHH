import SwiftUI

/// Circular avatar with border, matching the reference design's barber/user photos.
struct AvatarView: View {
    let url: URL?
    let size: CGFloat
    let showBorder: Bool

    init(url: URL? = nil, size: CGFloat = BHHTheme.AvatarSize.md, showBorder: Bool = true) {
        self.url = url
        self.size = size
        self.showBorder = showBorder
    }

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        placeholder
                    default:
                        ProgressView()
                            .frame(width: size, height: size)
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if showBorder {
                Circle()
                    .stroke(BHHTheme.Colors.border, lineWidth: 2)
            }
        }
    }

    private var placeholder: some View {
        Image(systemName: "person.crop.circle.fill")
            .resizable()
            .foregroundStyle(BHHTheme.Colors.textTertiary)
            .accessibilityLabel("User avatar")
    }
}

#Preview("Avatars") {
    HStack(spacing: 16) {
        AvatarView(size: BHHTheme.AvatarSize.sm)
        AvatarView(size: BHHTheme.AvatarSize.md)
        AvatarView(size: BHHTheme.AvatarSize.lg)
        AvatarView(size: BHHTheme.AvatarSize.xl)
    }
    .padding()
}
