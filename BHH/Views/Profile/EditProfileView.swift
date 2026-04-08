import SwiftUI
import PhotosUI

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: ProfileViewModel
    @State private var displayName: String
    @State private var bio: String
    @State private var isSaving = false
    @State private var isUploadingAvatar = false
    @State private var toast: BHHToast?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var avatarURL: URL?

    private let service = SupabaseService.shared

    init(viewModel: ProfileViewModel) {
        self.viewModel = viewModel
        _displayName = State(initialValue: viewModel.profile?.displayName ?? "")
        _bio = State(initialValue: viewModel.profile?.bio ?? "")
        _avatarURL = State(initialValue: viewModel.profile?.avatarURL)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: BHHTheme.Spacing.xxl) {
                // Avatar with photo picker
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    ZStack(alignment: .bottomTrailing) {
                        if isUploadingAvatar {
                            ProgressView()
                                .frame(width: BHHTheme.AvatarSize.xl, height: BHHTheme.AvatarSize.xl)
                        } else {
                            AvatarView(url: avatarURL, size: BHHTheme.AvatarSize.xl)
                        }
                        Image(systemName: "camera.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(BHHTheme.Colors.accent)
                            .background(Circle().fill(BHHTheme.Colors.backgroundPrimary).padding(2))
                    }
                }
                .padding(.top, BHHTheme.Spacing.lg)
                .onChange(of: selectedPhoto) { _, newValue in
                    if let newValue { uploadPhoto(newValue) }
                }

                // Display Name
                BHHCard {
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
                        Text("Display Name")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)

                        TextField("Your name", text: $displayName)
                            .font(BHHTheme.Typography.body)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                            .textInputAutocapitalization(.words)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)

                // Bio
                BHHCard {
                    VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
                        Text("Bio")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textSecondary)

                        TextField("Tell us about yourself", text: $bio, axis: .vertical)
                            .font(BHHTheme.Typography.body)
                            .foregroundStyle(BHHTheme.Colors.textPrimary)
                            .lineLimit(3...6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, BHHTheme.Spacing.lg)

                // Save button
                BHHButton(title: isSaving ? "Saving..." : "Save Changes", style: .primary) {
                    save()
                }
                .disabled(isSaving || displayName.isEmpty)
                .padding(.horizontal, BHHTheme.Spacing.lg)
            }
            .padding(.bottom, BHHTheme.Spacing.xl)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .navigationTitle("Edit Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .foregroundStyle(BHHTheme.Colors.textSecondary)
            }
        }
        .bhhToast(item: $toast)
    }

    private func save() {
        isSaving = true
        Task {
            await viewModel.updateProfile(displayName: displayName, bio: bio)
            isSaving = false
            if viewModel.error != nil {
                BHHHaptics.error()
                toast = BHHToast(text: "Couldn't save profile. Please try again.", style: .error)
            } else {
                BHHHaptics.success()
                dismiss()
            }
        }
    }

    private func uploadPhoto(_ item: PhotosPickerItem) {
        isUploadingAvatar = true
        Task {
            defer { isUploadingAvatar = false }
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                toast = BHHToast(text: "Couldn't load image.", style: .error)
                return
            }
            // Compress to JPEG
            guard let uiImage = UIImage(data: data),
                  let jpeg = uiImage.jpegData(compressionQuality: 0.8) else {
                toast = BHHToast(text: "Couldn't process image.", style: .error)
                return
            }
            do {
                let url = try await service.uploadAvatar(imageData: jpeg)
                avatarURL = url
                BHHHaptics.success()
            } catch {
                toast = BHHToast(text: "Couldn't upload photo. Please try again.", style: .error)
            }
        }
    }
}
