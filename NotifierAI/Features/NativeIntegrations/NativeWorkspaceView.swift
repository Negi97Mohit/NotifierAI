import SwiftUI

/// Dedicated interactive workspace for native Apple iOS integrations:
/// Calendar (EventKit), Reminders (EventKit), Contacts (CNContactStore), and App Intents / Shortcuts.
public struct NativeWorkspaceView: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var newEventTitle = ""
    @State private var newEventDate = Date().addingTimeInterval(3600)
    @State private var conflictSummary: String?

    @State private var newReminderTitle = ""
    @State private var contactQuery = ""
    @State private var errorMessage: String?

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            List {
                calendarSection
                remindersSection
                contactsSection
                shortcutsSection

                if let errorMessage {
                    Section("Notice") {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Native iOS Services")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var calendarSection: some View {
        Section("Apple Calendar (EventKit)") {
            HStack {
                Text("Permission")
                Spacer()
                StatusPill(
                    title: container.permissionManager.calendarState.rawValue,
                    color: container.permissionManager.calendarState == .authorized ? .green : .orange
                )
            }

            Button {
                Task {
                    do {
                        _ = try await container.calendarService.fetchUpcomingEvents()
                        errorMessage = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } label: {
                Label("Load Upcoming Events", systemImage: "arrow.clockwise")
            }

            ForEach(container.calendarService.upcomingEvents.prefix(5)) { event in
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.subheadline.weight(.medium))
                    Text("\(event.startDate.formatted(date: .abbreviated, time: .shortened)) • \(event.calendarTitle)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            TextField("New Event Title", text: $newEventTitle)
            DatePicker("Start Time", selection: $newEventDate)

            HStack {
                Button("Check Conflicts") {
                    Task {
                        do {
                            let report = try await container.calendarService.checkConflicts(startDate: newEventDate)
                            conflictSummary = report.hasConflicts
                                ? "Overlaps with: \(report.conflictingEvents.map(\.title).joined(separator: ", "))"
                                : "No conflicts detected in this 60-minute slot."
                            errorMessage = nil
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("Create Event") {
                    Task {
                        do {
                            _ = try await container.calendarService.createEvent(
                                title: newEventTitle.isEmpty ? "NotifierAI Event" : newEventTitle,
                                startDate: newEventDate
                            )
                            newEventTitle = ""
                            conflictSummary = "Event created in Apple Calendar."
                            errorMessage = nil
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
            }

            if let conflictSummary {
                Text(conflictSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var remindersSection: some View {
        Section("Apple Reminders (EventKit)") {
            HStack {
                Text("Permission")
                Spacer()
                StatusPill(
                    title: container.permissionManager.remindersState.rawValue,
                    color: container.permissionManager.remindersState == .authorized ? .green : .orange
                )
            }

            Button {
                Task {
                    do {
                        _ = try await container.remindersService.fetchIncompleteReminders()
                        errorMessage = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } label: {
                Label("Load Incomplete Reminders", systemImage: "checklist")
            }

            ForEach(container.remindersService.reminders.prefix(5)) { reminder in
                Button {
                    Task {
                        do {
                            try await container.remindersService.setCompleted(true, reminderID: reminder.id)
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(reminder.title)
                                .foregroundStyle(.primary)
                            Text(reminder.listTitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            HStack {
                TextField("New Reminder Title", text: $newReminderTitle)
                Button("Add") {
                    Task {
                        do {
                            _ = try await container.remindersService.createReminder(title: newReminderTitle)
                            newReminderTitle = ""
                            errorMessage = nil
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
                .disabled(newReminderTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var contactsSection: some View {
        Section("Apple Contacts") {
            HStack {
                Text("Permission")
                Spacer()
                StatusPill(
                    title: container.permissionManager.contactsState.rawValue,
                    color: container.permissionManager.contactsState == .authorized ? .green : .orange
                )
            }

            HStack {
                TextField("Search contacts by name", text: $contactQuery)
                Button("Search") {
                    Task {
                        do {
                            _ = try await container.contactsService.searchContacts(query: contactQuery)
                            errorMessage = nil
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
            }

            ForEach(container.contactsService.searchResults.prefix(5)) { contact in
                VStack(alignment: .leading, spacing: 2) {
                    Text(contact.fullName)
                        .font(.subheadline.weight(.medium))
                    if let email = contact.emails.first ?? contact.phoneNumbers.first {
                        Text(email)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var shortcutsSection: some View {
        Section("App Intents & Shortcuts") {
            Text("NotifierAI exposes 'Check Upcoming Schedule', 'Create NotifierAI Reminder', and 'Analyze Notification in NotifierAI' to Siri and the Apple Shortcuts app automatically via AppShortcutsProvider.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
