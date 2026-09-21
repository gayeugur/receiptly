import Foundation
import UserNotifications

/// iOS, uygulama açıkken bildirimleri varsayılan olarak göstermez.
/// Bu temsilci sayesinde hatırlatmalar uygulama kullanılırken de banner olarak görünür.
final class ForegroundNotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ForegroundNotificationPresenter()

    /// Uygulama açılırken bir kez çağrılır.
    static func install() {
        UNUserNotificationCenter.current().delegate = shared
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
