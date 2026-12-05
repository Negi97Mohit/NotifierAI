import Foundation
import UserNotifications
import UIKit

struct OutboxItem: Identifiable, Codable {
    var id = UUID()
    var date: Date
    var appName: String
    var summary: String
    var reply: String
}

enum OutboxStore {
    private static let key = "outbox"

    static func load() -> [OutboxItem] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let items = try? JSONDecoder().decode([OutboxItem].self, from: data) else { return [] }
        return items.sorted { $0.date > $1.date }
    }

    static func add(_ item: OutboxItem) {
        var items = load()
        items.insert(item, at: 0)
        if items.count > 100 { items = Array(items.prefix(100)) }
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
        NotificationCenter.default.post(name: .outboxDidChange, object: nil)
    }
}

extension Notification.Name {
    static let outboxDidChange = Notification.Name("outboxDidChange")
}

/// Posts NotifierAI's own notification containing the AI summary + actions.
final class NotificationManager {
    static let shared = NotificationManager()

    // Must match the Content Extension's UNNotificationExtensionCategory (optional phase 2).
    let categoryID = "NOTIFIER_AI"

    private let replyActionID = "QUICK_REPLY"
    private let copyActionID = "COPY_SUMMARY"

    func configure() {
        let reply = UNTextInputNotificationAction(
            identifier: replyActionID,
            title: "Quick Reply\u{2026}",
            options: [],
            textInputButtonTitle: "Save",
            textInputPlaceholder: "Type a reply\u{2026}")

        let copy = UNNotificationAction(identifier: copyActionID,
                                        title: "Copy Summary",
                                        options: [])

        let category = UNNotificationCategory(identifier: categoryID,
                                              actions: [reply, copy],
                                              intentIdentifiers: [],
                                              options: [])

        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories([category])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error {
                print("Notification authorization error: \(error)")
            } else {
                print("Notification authorization granted: \(granted)")
            }
        }
    }

    @MainActor
    func postSummary(_ result: NotificationSummary, appName: String, original: String) async {
        let content = UNMutableNotificationContent()
        content.title = "\(appName): \(result.summary)"
        content.body = result.suggestedReplies.isEmpty
            ? original
            : "Suggestions: " + result.suggestedReplies.joined(separator: "  |  ")
        content.sound = .default
        content.categoryIdentifier = categoryID
        content.threadIdentifier = appName   // groups per app in Notification Center
        content.userInfo = [
            "appName": appName,
            "summary": result.summary,
            "category": result.appCategory,
            "original": original,
            "replies": result.suggestedReplies
        ]

        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content,
                                            trigger: nil)   // deliver immediately
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            print("Failed to post notification: \(error)")
        }
    }

    func handle(response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let appName = info["appName"] as? String,
              let summary = info["summary"] as? String else { return }

        switch response.actionIdentifier {
        case replyActionID:
            if let text = (response as? UNTextInputNotificationResponse)?.userText,
               !text.trimmingCharacters(in: .whitespaces).isEmpty {
                OutboxStore.add(OutboxItem(date: .now, appName: appName,
                                           summary: summary, reply: text))
                print("Saved reply for \(appName)")
            }
        case copyActionID:
            UIPasteboard.general.string = summary
        default:
            break
        }
    }
}
