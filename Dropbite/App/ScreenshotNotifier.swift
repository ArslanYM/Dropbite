import AppKit
import UserNotifications

/// Optional local notifications for new screenshots. These are delivered by macOS
/// on this Mac only; nothing is sent over the network.
@MainActor
final class ScreenshotNotifier: NSObject, UNUserNotificationCenterDelegate {
    /// Called when the user clicks a notification.
    var onOpen: (() -> Void)?

    private var center: UNUserNotificationCenter { .current() }

    func requestAuthorization() {
        center.delegate = self
        center.requestAuthorization(options: [.alert]) { _, _ in }
    }

    func notify(about item: DropbiteItem) {
        center.delegate = self
        let content = UNMutableNotificationContent()
        content.title = item.kind == .recording ? L("New screen recording") : L("New screenshot")
        content.body = item.title
        let request = UNNotificationRequest(identifier: "screenshot-\(item.id)", content: content, trigger: nil)
        center.add(request, withCompletionHandler: nil)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            self.onOpen?()
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner])
    }
}
