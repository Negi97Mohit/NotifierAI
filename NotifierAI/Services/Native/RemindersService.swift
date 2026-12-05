import Foundation
import Observation
import EventKit

public struct ReminderItemSummary: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let dueDate: Date?
    public let isCompleted: Bool
    public let listTitle: String
    public let notes: String?
}

/// Real EventKit Reminders integration: reads incomplete reminders, creates reminders, and toggles completion.
@MainActor
@Observable
public final class RemindersService {
    public private(set) var reminders: [ReminderItemSummary] = []
    public private(set) var lastError: String?

    private let permissionManager: PermissionManager
    private var eventStore: EKEventStore { permissionManager.eventStore }

    public init(permissionManager: PermissionManager) {
        self.permissionManager = permissionManager
    }

    public func ensureAuthorized() async throws {
        permissionManager.refreshAllStatuses()
        if permissionManager.remindersState == .authorized { return }
        if permissionManager.remindersState == .notDetermined {
            let granted = try await permissionManager.requestRemindersAccess()
            if !granted {
                throw NSError(domain: "NotifierAI.Reminders", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Reminders access was not granted."
                ])
            }
            return
        }
        throw NSError(domain: "NotifierAI.Reminders", code: 2, userInfo: [
            NSLocalizedDescriptionKey: "Reminders access is \(permissionManager.remindersState.rawValue). Enable Full Access in iOS Settings."
        ])
    }

    @discardableResult
    public func fetchIncompleteReminders() async throws -> [ReminderItemSummary] {
        try await ensureAuthorized()
        let predicate = eventStore.predicateForIncompleteReminders(
            withDueDateStarting: nil,
            ending: nil,
            calendars: nil
        )

        let fetched: [EKReminder] = await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { items in
                continuation.resume(returning: items ?? [])
            }
        }

        let mapped = fetched.map { item in
            ReminderItemSummary(
                id: item.calendarItemIdentifier,
                title: item.title ?? "(Untitled Reminder)",
                dueDate: item.dueDateComponents?.date,
                isCompleted: item.isCompleted,
                listTitle: item.calendar.title,
                notes: item.notes
            )
        }
        .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }

        self.reminders = mapped
        self.lastError = nil
        return mapped
    }

    @discardableResult
    public func createReminder(title: String, dueDate: Date? = nil, notes: String? = nil) async throws -> ReminderItemSummary {
        try await ensureAuthorized()
        guard let targetCalendar = eventStore.defaultCalendarForNewReminders() else {
            throw NSError(domain: "NotifierAI.Reminders", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "No default Reminders list is configured on this device."
            ])
        }

        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = title
        reminder.notes = notes
        reminder.calendar = targetCalendar
        if let dueDate {
            reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: dueDate)
        }

        try eventStore.save(reminder, commit: true)
        _ = try? await fetchIncompleteReminders()

        return ReminderItemSummary(
            id: reminder.calendarItemIdentifier,
            title: reminder.title ?? title,
            dueDate: dueDate,
            isCompleted: reminder.isCompleted,
            listTitle: targetCalendar.title,
            notes: reminder.notes
        )
    }

    public func setCompleted(_ completed: Bool, reminderID: String) async throws {
        try await ensureAuthorized()
        guard let item = eventStore.calendarItem(withIdentifier: reminderID) as? EKReminder else {
            throw NSError(domain: "NotifierAI.Reminders", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "Reminder could not be found in EventKit."
            ])
        }
        item.isCompleted = completed
        item.completionDate = completed ? Date() : nil
        try eventStore.save(item, commit: true)
        _ = try? await fetchIncompleteReminders()
    }
}
