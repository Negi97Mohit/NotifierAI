import AppIntents

/// This intent is called by the Shortcuts "When I receive a notification" automation.
/// The automation passes the notification's title/subtitle/message into these parameters,
/// on-device AI summarizes it, and NotifierAI posts its own actionable notification.
struct HandleNotificationIntent: AppIntent {

    static var title: LocalizedStringResource = "Summarize Notification"
    static var description: IntentDescription = IntentDescription(
        "Summarizes a notification with on-device AI and shows quick replies."
    )

    @Parameter(title: "App Name",
               description: "Name of the app the notification came from, e.g. Slack")
    var appName: String

    @Parameter(title: "Notification Title",
               description: "The notification's title. Optional - some apps leave it empty.")
    var title: String?

    @Parameter(title: "Notification Subtitle",
               description: "The notification's subtitle. Optional - some apps leave it empty.")
    var subtitle: String?

    @Parameter(title: "Notification Message",
               description: "The notification's body text. This is the field that always carries content.")
    var message: String

    func perform() async throws -> some IntentResult {
        let result = await Summarizer.shared.summarize(
            appName: appName, title: title, subtitle: subtitle, message: message)

        let original = [title, subtitle, message]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        await NotificationManager.shared.postSummary(result, appName: appName, original: original)
        return .result()
    }
}
