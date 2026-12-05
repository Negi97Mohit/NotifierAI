import Foundation
import FoundationModels

/// The structured output the on-device model produces for each notification.
@Generable
struct NotificationSummary {
    @Guide(description: "One short sentence, maximum 15 words, summarizing the notification")
    var summary: String

    @Guide(description: "Category of the app, e.g. messaging, food delivery, email, banking, calendar")
    var appCategory: String

    @Guide(description: "True if it would make sense for the user to send a reply to this notification")
    var replyMakesSense: Bool

    @Guide(description: "Up to 3 very short suggested replies. Use an empty list if no reply makes sense.")
    var suggestedReplies: [String]

    init(summary: String, appCategory: String, replyMakesSense: Bool, suggestedReplies: [String]) {
        self.summary = summary
        self.appCategory = appCategory
        self.replyMakesSense = replyMakesSense
        self.suggestedReplies = suggestedReplies
    }
}

/// Talks to Apple's on-device Foundation Model (Apple Intelligence).
/// Everything runs on the device - no network, no API keys.
final class Summarizer {
    static let shared = Summarizer()

    var isModelAvailable: Bool {
        SystemLanguageModel.default.isAvailable
    }

    /// Always returns something usable: if the model is missing or errors,
    /// we fall back to showing the raw notification text.
    func summarize(appName: String, title: String?, subtitle: String?, message: String) async -> NotificationSummary {
        let raw = [title, subtitle, message]
            .compactMap { $0 }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " \u{00B7} ")

        guard SystemLanguageModel.default.isAvailable else {
            return NotificationSummary(summary: raw, appCategory: "unknown",
                                       replyMakesSense: true, suggestedReplies: [])
        }

        let instructions = """
        You are NotifierAI, a terse phone-notification assistant. You summarize each incoming \
        notification in one short sentence and suggest quick replies. Never invent facts that \
        are not present in the notification text. If the notification is not something a person \
        can reply to, return an empty suggestedReplies list.
        """

        let prompt = """
        App: \(appName)
        Notification: \(raw)

        Summarize it and suggest up to 3 quick replies.
        """

        let session = LanguageModelSession(instructions: instructions)
        do {
            let response = try await session.respond(to: prompt, generating: NotificationSummary.self)
            return response.content
        } catch {
            print("Summarizer error: \(error)")
            return NotificationSummary(summary: raw, appCategory: "unknown",
                                       replyMakesSense: true, suggestedReplies: [])
        }
    }
}
