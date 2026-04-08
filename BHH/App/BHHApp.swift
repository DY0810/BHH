import SwiftUI

@main
struct BHHApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var isCheckingSession = true
    private var service = SupabaseService.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if isCheckingSession {
                    ProgressView()
                        .tint(BHHTheme.Colors.accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(BHHTheme.Colors.backgroundSecondary)
                } else if service.isAuthenticated {
                    ContentView()
                } else {
                    AuthView()
                }
            }
            .task {
                // Start location services in parallel with session restore
                LocationService.shared.requestPermission()
                LocationService.shared.startUpdating()
                await service.restoreSession()
                isCheckingSession = false
            }
        }
    }
}

// MARK: - App Delegate (Push Notifications)

final class AppDelegate: NSObject, UIApplicationDelegate {
    let pushService = PushNotificationService()
    private let notificationHandler = NotificationHandler()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = notificationHandler
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        pushService.handleTokenRegistration(deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("Push registration failed: \(error.localizedDescription)")
    }
}
