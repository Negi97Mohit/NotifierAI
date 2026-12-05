import SwiftUI

public struct PermissionsSettingsView: View {
    @Bindable var container: AppContainer

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        List {
            Section {
                Text("Permissions enable NotifierAI to read/create Calendar events, manage Reminders, look up Contacts, and deliver local notifications. Denied permissions can be updated anytime in iOS Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("System Frameworks") {
                permissionRow(
                    title: "Calendar",
                    subtitle: "Read events, check conflicts, create events",
                    state: container.permissionManager.calendarState,
                    systemImage: "calendar"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestCalendarAccess()
                        container.integrationRegistry.rebuildRegistry()
                    }
                }

                permissionRow(
                    title: "Reminders",
                    subtitle: "List tasks, create & complete reminders",
                    state: container.permissionManager.remindersState,
                    systemImage: "checklist"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestRemindersAccess()
                        container.integrationRegistry.rebuildRegistry()
                    }
                }

                permissionRow(
                    title: "Contacts",
                    subtitle: "Look up contact details for actions",
                    state: container.permissionManager.contactsState,
                    systemImage: "person.crop.circle"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestContactsAccess()
                        container.integrationRegistry.rebuildRegistry()
                    }
                }

                permissionRow(
                    title: "Notifications",
                    subtitle: "Deliver local follow-up alerts",
                    state: container.permissionManager.notificationsState,
                    systemImage: "bell.badge"
                ) {
                    Task {
                        _ = try? await container.permissionManager.requestNotificationAccess()
                    }
                }
            }

            Section("Network & Security") {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Local Network")
                        .font(.subheadline.weight(.medium))
                    Text("iOS prompts automatically the first time you connect to an MCP or REST server on your local Wi-Fi.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }

            Section {
                Button {
                    container.permissionManager.openAppSettings()
                } label: {
                    Label("Open iOS App Settings", systemImage: "gear")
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
        subtitle: String,
        state: SystemPermissionState,
        systemImage: String,
        requestAction: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            if state == .notDetermined {
                Button("Allow") {
                    requestAction()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .fixedSize()
            } else if state == .denied || state == .restricted {
                Button("Settings") {
                    container.permissionManager.openAppSettings()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.orange)
                .fixedSize()
            } else {
                StatusPill(title: state.rawValue, color: .green)
            }
        }
        .padding(.vertical, 2)
    }
}
