import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct PermissionsSettingsView: View {
    @Bindable var container: AppContainer
    @State private var feedback: String?

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        List {
            Section {
                Text("Permissions are requested only when you activate the corresponding feature. Nothing is requested silently at startup.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("System Frameworks") {
                permissionRow(
                    title: "Calendar (EventKit)",
                    state: container.permissionManager.calendarState,
                    systemImage: "calendar"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestCalendarAccess()
                        container.integrationRegistry.rebuildRegistry()
                    }
                }

                permissionRow(
                    title: "Reminders (EventKit)",
                    state: container.permissionManager.remindersState,
                    systemImage: "checklist"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestRemindersAccess()
                        container.integrationRegistry.rebuildRegistry()
                    }
                }

                permissionRow(
                    title: "Contacts (CNContactStore)",
                    state: container.permissionManager.contactsState,
                    systemImage: "person.crop.circle"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestContactsAccess()
                        container.integrationRegistry.rebuildRegistry()
                    }
                }

                permissionRow(
                    title: "Notifications (UserNotifications)",
                    state: container.permissionManager.notificationsState,
                    systemImage: "bell.badge"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestNotificationAccess()
                    }
                }
            }

            Section {
                Button("Open iOS App Settings") {
                    #if canImport(UIKit)
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                    #endif
                }
            }

            if let feedback {
                Section {
                    Text(feedback)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
        .navigationTitle("Permissions")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            container.permissionManager.refreshAllStatuses()
        }
    }

    private func permissionRow(
        title: String,
        state: SystemPermissionState,
        systemImage: String,
        requestAction: @escaping () -> Void
    ) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            if state == .notDetermined {
                Button("Request") {
                    requestAction()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                StatusPill(
                    title: state.rawValue,
                    color: state == .authorized ? .green : .orange
                )
            }
        }
    }
}
