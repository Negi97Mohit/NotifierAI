import SwiftUI
import UserNotifications
import UserNotificationsUI

/// The long-press panel: shows the summary + tappable suggested-reply chips.
/// Add this via File > New > Target > Notification Content Extension (see README step 6).
struct ReplyPanelView: View {
    let appName: String
    let summary: String
    let replies: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("NotifierAI", systemImage: "sparkles")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("\(appName): \(summary)")
                .font(.headline)

            if !replies.isEmpty {
                Text("Tap a suggestion to copy it, then paste in \(appName):")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(replies, id: \.self) { reply in
                    Button {
                        UIPasteboard.general.string = reply
                    } label: {
                        Text(reply)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.thinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding()
    }
}

class NotificationViewController: UIViewController, UNNotificationContentExtension {

    func didReceive(_ notification: UNNotification) {
        let content = notification.request.content
        let appName = content.userInfo["appName"] as? String ?? "App"
        let summary = content.userInfo["summary"] as? String ?? content.body
        let replies = content.userInfo["replies"] as? [String] ?? []

        let host = UIHostingController(rootView: ReplyPanelView(appName: appName,
                                                                summary: summary,
                                                                replies: replies))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}
