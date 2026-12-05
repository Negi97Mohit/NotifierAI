import Foundation
import Observation
import EventKit

public struct CalendarEventSummary: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let location: String?
    public let calendarTitle: String
    public let isAllDay: Bool
}

public struct CalendarConflictReport: Sendable {
    public let windowStart: Date
    public let windowEnd: Date
    public let conflictingEvents: [CalendarEventSummary]

    public var hasConflicts: Bool { !conflictingEvents.isEmpty }
}

/// Real EventKit Calendar integration: reads upcoming events, creates events, and detects scheduling conflicts.
@MainActor
@Observable
public final class CalendarService {
    public private(set) var upcomingEvents: [CalendarEventSummary] = []
    public private(set) var lastError: String?

    private let permissionManager: PermissionManager
    private var eventStore: EKEventStore { permissionManager.eventStore }

    public init(permissionManager: PermissionManager) {
        self.permissionManager = permissionManager
    }

    public func ensureAuthorized() async throws {
        permissionManager.refreshAllStatuses()
        if permissionManager.calendarState == .authorized { return }
        if permissionManager.calendarState == .notDetermined {
            let granted = try await permissionManager.requestCalendarAccess()
            if !granted {
                throw NSError(domain: "NotifierAI.Calendar", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Calendar access was not granted."
                ])
            }
            return
        }
        throw NSError(domain: "NotifierAI.Calendar", code: 2, userInfo: [
            NSLocalizedDescriptionKey: "Calendar access is \(permissionManager.calendarState.rawValue). Enable Full Access in iOS Settings."
        ])
    }

    @discardableResult
    public func fetchUpcomingEvents(daysAhead: Int = 14) async throws -> [CalendarEventSummary] {
        try await ensureAuthorized()
        let start = Date()
        let end = Calendar.current.date(byAdding: .day, value: daysAhead, to: start) ?? start.addingTimeInterval(86400 * 14)
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = eventStore.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                CalendarEventSummary(
                    id: event.eventIdentifier ?? UUID().uuidString,
                    title: event.title ?? "(Untitled Event)",
                    startDate: event.startDate,
                    endDate: event.endDate,
                    location: event.location,
                    calendarTitle: event.calendar.title,
                    isAllDay: event.isAllDay
                )
            }
        self.upcomingEvents = events
        self.lastError = nil
        return events
    }

    public func checkConflicts(startDate: Date, durationMinutes: Int = 60) async throws -> CalendarConflictReport {
        try await ensureAuthorized()
        let endDate = startDate.addingTimeInterval(TimeInterval(max(15, durationMinutes) * 60))
        let predicate = eventStore.predicateForEvents(withStart: startDate, end: endDate, calendars: nil)
        let overlapping = eventStore.events(matching: predicate)
            .filter { !$0.isAllDay }
            .map { event in
                CalendarEventSummary(
                    id: event.eventIdentifier ?? UUID().uuidString,
                    title: event.title ?? "(Untitled Event)",
                    startDate: event.startDate,
                    endDate: event.endDate,
                    location: event.location,
                    calendarTitle: event.calendar.title,
                    isAllDay: event.isAllDay
                )
            }
        return CalendarConflictReport(windowStart: startDate, windowEnd: endDate, conflictingEvents: overlapping)
    }

    @discardableResult
    public func createEvent(
        title: String,
        startDate: Date,
        durationMinutes: Int = 60,
        location: String? = nil,
        notes: String? = nil
    ) async throws -> CalendarEventSummary {
        try await ensureAuthorized()
        guard let targetCalendar = eventStore.defaultCalendarForNewEvents else {
            throw NSError(domain: "NotifierAI.Calendar", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "No writable default calendar is configured on this device."
            ])
        }

        let event = EKEvent(eventStore: eventStore)
        event.title = title
        event.startDate = startDate
        event.endDate = startDate.addingTimeInterval(TimeInterval(max(15, durationMinutes) * 60))
        event.location = location
        event.notes = notes
        event.calendar = targetCalendar

        try eventStore.save(event, span: .thisEvent, commit: true)
        _ = try? await fetchUpcomingEvents()

        return CalendarEventSummary(
            id: event.eventIdentifier ?? UUID().uuidString,
            title: event.title ?? title,
            startDate: event.startDate,
            endDate: event.endDate,
            location: event.location,
            calendarTitle: targetCalendar.title,
            isAllDay: event.isAllDay
        )
    }
}
