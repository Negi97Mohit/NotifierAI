import Foundation
import Observation
import UserNotifications

/// Manages NotifierAI's own notification categories, actionable buttons, and local test notifications.
/// iOS sandboxing prevents third-party apps from reading notifications belonging to other apps;
/// this manager implements legitimate UserNotifications support for NotifierAI itself.
@MainActor
@Observable
public final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    public static let actionableCategoryID = "NOTIFIERAI_ACTIONABLE"
    public static let inspectActionID = "NOTIFIERAI_INSPECT"
    public static let createReminderActionID = "NOTIFIERAI_REMIND"

    public private(set) var lastHandledNotificationPayload: (title: String, body: String, actionID: String)?

    private let permissionManager: PermissionManager
    public var onNotificationAction: ((String, String, String) -> Void)?

    public init(permissionManager: PermissionManager) {
        self.permissionManager = permissionManager
        super.init()
        configureCategories()
        UNUserNotificationCenter.current().delegate = self
    }

    public func configureCategories() {
        let inspectAction = UNNotificationAction(
            identifier: Self.inspectActionID,
            title: "Analyze in NotifierAI",
            options: [.foreground]
        )
        let remindAction = UNNotificationAction(
            identifier: Self.createReminderActionID,
            title: "Save Follow-up",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: Self.actionableCategoryID,
            actions: [inspectAction, remindAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    public func scheduleLocalPreviewNotification(title: String, body: String, delaySeconds: TimeInterval = 2) async throws {
        permissionManager.refreshAllStatuses()
        if permissionManager.notificationsState == .notDetermined {
            let granted = try await permissionManager.requestNotificationAccess()
            if !granted {
                throw NSError(domain: "NotifierAI.Notifications", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Notification permission was denied."
                ])
            }
        } else if permissionManager.notificationsState != .authorized {
            throw NSError(domain: "NotifierAI.Notifications", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Notifications are \(permissionManager.notificationsState.rawValue). Enable them in iOS Settings."
            ])
        }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = Self.actionableCategoryID

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delaySeconds), repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        try await UNUserNotificationCenter.current().add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let title = response.notification.request.content.title
        let body = response.notification.request.content.body
        let actionID = response.actionIdentifier
        await MainActor.run {
            self.lastHandledNotificationPayload = (title, body, actionID)
            self.onNotificationAction?(title, body, actionID)
        }
    }
}
