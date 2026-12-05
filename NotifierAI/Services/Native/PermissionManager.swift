import Foundation
import Observation
import EventKit
import Contacts
import UserNotifications

public enum SystemPermissionState: String, Sendable {
    case notDetermined = "Not Requested"
    case authorized = "Authorized"
    case denied = "Denied"
    case restricted = "Restricted"
    case writeOnly = "Write Only"
}

/// Manages transparent, on-demand permission requests for Calendar, Reminders, Contacts, and Notifications.
/// Never prompts at launch; prompts only when the user explicitly activates a feature requiring the scope.
@MainActor
@Observable
public final class PermissionManager {
    public private(set) var calendarState: SystemPermissionState = .notDetermined
    public private(set) var remindersState: SystemPermissionState = .notDetermined
    public private(set) var contactsState: SystemPermissionState = .notDetermined
    public private(set) var notificationsState: SystemPermissionState = .notDetermined

    public let eventStore = EKEventStore()
    public let contactStore = CNContactStore()

    public init() {
        refreshAllStatuses()
    }

    public func refreshAllStatuses() {
        calendarState = mapEventKitStatus(EKEventStore.authorizationStatus(for: .event))
        remindersState = mapEventKitStatus(EKEventStore.authorizationStatus(for: .reminder))
        contactsState = mapContactsStatus(CNContactStore.authorizationStatus(for: .contacts))
        Task {
            await refreshNotificationStatus()
        }
    }

    public func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: notificationsState = .notDetermined
        case .authorized, .provisional, .ephemeral: notificationsState = .authorized
        case .denied: notificationsState = .denied
        @unknown default: notificationsState = .restricted
        }
    }

    public func requestCalendarAccess() async throws -> Bool {
        let granted = try await eventStore.requestFullAccessToEvents()
        refreshAllStatuses()
        return granted
    }

    public func requestRemindersAccess() async throws -> Bool {
        let granted = try await eventStore.requestFullAccessToReminders()
        refreshAllStatuses()
        return granted
    }

    public func requestContactsAccess() async throws -> Bool {
        let granted = try await contactStore.requestAccess(for: .contacts)
        refreshAllStatuses()
        return granted
    }

    public func requestNotificationAccess() async throws -> Bool {
        let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refreshNotificationStatus()
        return granted
    }

    public func state(for scope: PermissionScope) -> SystemPermissionState {
        switch scope {
        case .calendar: return calendarState
        case .reminders: return remindersState
        case .contacts: return contactsState
        case .notifications: return notificationsState
        case .localNetwork, .keychain: return .authorized
        }
    }

    public func areAllGranted(_ scopes: [PermissionScope]) -> Bool {
        scopes.allSatisfy { state(for: $0) == .authorized }
    }

    private func mapEventKitStatus(_ status: EKAuthorizationStatus) -> SystemPermissionState {
        switch status {
        case .notDetermined: return .notDetermined
        case .fullAccess: return .authorized
        case .writeOnly: return .writeOnly
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .restricted
        }
    }

    private func mapContactsStatus(_ status: CNAuthorizationStatus) -> SystemPermissionState {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized, .limited: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .restricted
        }
    }
}
