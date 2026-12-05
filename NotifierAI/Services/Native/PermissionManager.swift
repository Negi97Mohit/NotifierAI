import Foundation
import Observation
import EventKit
import Contacts
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

public enum SystemPermissionState: String, Sendable {
    case notDetermined = "Not Requested"
    case authorized = "Authorized"
    case denied = "Denied"
    case restricted = "Restricted"
    case writeOnly = "Write Only"
}

/// Manages onboarding state and transparent permission requests for Calendar, Reminders, Contacts, and Notifications.
/// Upfront onboarding explains every scope clearly and requests only user-selected permissions;
/// any skipped scope is requested only on-demand if a user later triggers a feature that needs it.
@MainActor
@Observable
public final class PermissionManager {
    public private(set) var calendarState: SystemPermissionState = .notDetermined
    public private(set) var remindersState: SystemPermissionState = .notDetermined
    public private(set) var contactsState: SystemPermissionState = .notDetermined
    public private(set) var notificationsState: SystemPermissionState = .notDetermined
    public private(set) var hasCompletedOnboarding: Bool

    public let eventStore = EKEventStore()
    public let contactStore = CNContactStore()

    private let defaults: UserDefaults
    private let onboardingKey = "notifierai.has_completed_onboarding"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hasCompletedOnboarding = defaults.bool(forKey: onboardingKey)
        refreshAllStatuses()
    }

    public func completeOnboarding() {
        hasCompletedOnboarding = true
        defaults.set(true, forKey: onboardingKey)
    }

    public func resetOnboarding() {
        hasCompletedOnboarding = false
        defaults.set(false, forKey: onboardingKey)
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

    /// Requests only the permissions enabled by the user whose current state is `.notDetermined`.
    public func requestPermissionsUpfront(
        calendar: Bool,
        reminders: Bool,
        contacts: Bool,
        notifications: Bool
    ) async {
        refreshAllStatuses()
        await refreshNotificationStatus()

        if calendar && calendarState == .notDetermined {
            _ = try? await requestCalendarAccess()
        }
        if reminders && remindersState == .notDetermined {
            _ = try? await requestRemindersAccess()
        }
        if contacts && contactsState == .notDetermined {
            _ = try? await requestContactsAccess()
        }
        if notifications && notificationsState == .notDetermined {
            _ = try? await requestNotificationAccess()
        }
        refreshAllStatuses()
        await refreshNotificationStatus()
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

    public func openAppSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #endif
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
