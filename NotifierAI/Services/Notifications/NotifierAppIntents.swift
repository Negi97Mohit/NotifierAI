import Foundation
import AppIntents
import EventKit

/// Exposes NotifierAI actions to Apple Shortcuts, Spotlight, and Siri using App Intents.
public struct CheckUpcomingScheduleIntent: AppIntent {
    public static var title: LocalizedStringResource = "Check Upcoming Schedule"
    public static var description = IntentDescription("Reads your next 24 hours of EventKit calendar events via NotifierAI.")
    public static var openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = EKEventStore()
        let status = EKEventStore.authorizationStatus(for: .event)
        guard status == .fullAccess else {
            return .result(dialog: "Calendar access is not yet authorized in NotifierAI. Open NotifierAI to grant permission.")
        }

        let start = Date()
        let end = start.addingTimeInterval(86400)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }

        if events.isEmpty {
            return .result(dialog: "You have no calendar events scheduled in the next 24 hours.")
        }
        let first = events[0]
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return .result(dialog: "You have \(events.count) upcoming event(s). Next: \(first.title ?? "Event") at \(formatter.string(from: first.startDate)).")
    }
}

public struct CreateNotifierReminderIntent: AppIntent {
    public static var title: LocalizedStringResource = "Create NotifierAI Reminder"
    public static var description = IntentDescription("Adds a follow-up reminder directly into Apple Reminders via NotifierAI.")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Reminder Title")
    public var reminderTitle: String

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = EKEventStore()
        let status = EKEventStore.authorizationStatus(for: .reminder)
        guard status == .fullAccess, let defaultList = store.defaultCalendarForNewReminders() else {
            return .result(dialog: "Reminders access is required in NotifierAI before saving tasks.")
        }

        let reminder = EKReminder(eventStore: store)
        reminder.title = reminderTitle
        reminder.calendar = defaultList
        try store.save(reminder, commit: true)
        return .result(dialog: "Added reminder: \(reminderTitle)")
    }
}

public struct OpenNotifierSimulatorIntent: AppIntent {
    public static var title: LocalizedStringResource = "Analyze Notification in NotifierAI"
    public static var description = IntentDescription("Opens NotifierAI to classify text or a notification locally without an API key.")
    public static var openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        return .result(dialog: "Opening NotifierAI.")
    }
}

public struct NotifierAppShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckUpcomingScheduleIntent(),
            phrases: [
                "Check schedule in \(.applicationName)",
                "Check upcoming events with \(.applicationName)"
            ],
            shortTitle: "Upcoming Schedule",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: OpenNotifierSimulatorIntent(),
            phrases: [
                "Open \(.applicationName) analyzer",
                "Analyze notification in \(.applicationName)"
            ],
            shortTitle: "Analyze Notification",
            systemImageName: "bell.badge"
        )
    }
}
