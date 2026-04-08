import SwiftUI

struct SettingsView: View {
    @State private var showSignOutConfirmation = false
    @State private var notificationsEnabled = true
    private let service = SupabaseService.shared

    var body: some View {
        List {
            // Account
            Section("Account") {
                HStack {
                    Label("Email", systemImage: "envelope")
                    Spacer()
                    Text(service.currentUser?.email ?? "")
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }

                Link(destination: SupabaseConfig.authURL.appendingPathComponent("recover")) {
                    Label("Change Password", systemImage: "key")
                }
            }

            // Notifications
            Section("Notifications") {
                Toggle(isOn: $notificationsEnabled) {
                    Label("Push Notifications", systemImage: "bell")
                }
                .tint(BHHTheme.Colors.accent)
                .onChange(of: notificationsEnabled) { _, enabled in
                    if enabled {
                        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                }
            }

            // About
            Section("About") {
                HStack {
                    Label("Version", systemImage: "info.circle")
                    Spacer()
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }
            }

            // Sign Out
            Section {
                Button(role: .destructive) {
                    showSignOutConfirmation = true
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Sign Out", isPresented: $showSignOutConfirmation) {
            Button("Sign Out", role: .destructive) { service.signOut() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to sign out?")
        }
    }
}
