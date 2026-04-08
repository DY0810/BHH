import Foundation
import UIKit
import UserNotifications
import Observation

@MainActor @Observable
final class PushNotificationService: NSObject {
    private(set) var isPermissionGranted = false
    private(set) var deviceToken: String?

    private let service = SupabaseService.shared

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { [weak self] granted, _ in
            Task { @MainActor in
                self?.isPermissionGranted = granted
                if granted {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }
        }
    }

    nonisolated func handleTokenRegistration(_ tokenData: Data) {
        let token = tokenData.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            self.deviceToken = token
            guard let userId = self.service.currentUser?.id else { return }
            try? await self.service.registerDeviceToken(userId: userId, token: token)
        }
    }

    func removeTokenOnLogout() {
        guard let token = deviceToken, let userId = service.currentUser?.id else { return }
        let svc = service
        Task {
            try? await svc.removeDeviceToken(userId: userId, token: token)
        }
        deviceToken = nil
    }
}
