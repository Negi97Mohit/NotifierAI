import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Renders rich, interactive, non-text-only outcomes for executed actions across
/// EventKit, Contacts, MCP tools, REST APIs, Shortcuts, and URL schemes.
public struct StructuredResponseView: View {
    public let result: ActionExecutionResult
    public let container: AppContainer
    public var onTriggerFollowUp: ((ActionFollowUp) -> Void)?

    @State private var completedReminderIDs: Set<String> = []
    @State private var showRawOutput = false
    @State private var copiedFeedback = false

    public init(
        result: ActionExecutionResult,
        container: AppContainer,
        onTriggerFollowUp: ((ActionFollowUp) -> Void)? = nil
    ) {
        self.result = result
        self.container = container
        self.onTriggerFollowUp = onTriggerFollowUp
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: NotifierTheme.Spacing.md) {
            statusHeader

            if let payload = result.responsePayload {
                payloadBody(payload)
            } else if let output = result.outputPayload, !output.isEmpty {
                rawTextBlock(output)
            }

            if !result.followUps.isEmpty {
                followUpStrip
            }

            if let fallbackURL = result.fallbackURL, result.status != .succeeded {
                Button {
                    Task { _ = await container.shortcutsService.openURL(fallbackURL) }
                } label: {
                    Label("Open Target App Directly", systemImage: "arrow.up.forward.app")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var statusHeader: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: result.status.systemImage)
                .font(.title3)
                .foregroundStyle(result.status.tintColor)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(result.title)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 4)
                    StatusPill(title: result.status.rawValue, color: result.status.tintColor)
                }
                Text(result.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func payloadBody(_ payload: ActionResponsePayload) -> some View {
        switch payload {
        case .calendarEvents(let events):
            if events.isEmpty {
                emptyPayloadCard(title: "No Upcoming Events", systemImage: "calendar")
            } else {
                VStack(spacing: 8) {
                    ForEach(events.prefix(8)) { event in
                        calendarEventCard(event)
                    }
                }
            }

        case .conflictReport(let report):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: report.hasConflicts ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                        .foregroundStyle(report.hasConflicts ? .orange : .green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(report.hasConflicts ? "\(report.conflictingEvents.count) Overlapping Event(s)" : "Slot Is Available")
                            .font(.subheadline.weight(.semibold))
                        Text("\(report.windowStart.formatted(date: .abbreviated, time: .shortened)) – \(report.windowEnd.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    (report.hasConflicts ? Color.orange : Color.green).opacity(0.1),
                    in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous)
                )

                ForEach(report.conflictingEvents.prefix(5)) { event in
                    calendarEventCard(event)
                }
            }

        case .reminders(let items):
            if items.isEmpty {
                emptyPayloadCard(title: "No Open Reminders", systemImage: "checklist")
            } else {
                VStack(spacing: 8) {
                    ForEach(items.prefix(10)) { item in
                        let isDone = item.isCompleted || completedReminderIDs.contains(item.id)
                        Button {
                            guard !isDone else { return }
                            Task {
                                try? await container.remindersService.setCompleted(true, reminderID: item.id)
                                completedReminderIDs.insert(item.id)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.body)
                                    .foregroundStyle(isDone ? .green : .accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.subheadline.weight(.medium))
                                        .strikethrough(isDone)
                                        .foregroundStyle(isDone ? .secondary : .primary)
                                    HStack(spacing: 6) {
                                        Text(item.listTitle)
                                        if let due = item.dueDate {
                                            Text("• \(due.formatted(date: .abbreviated, time: .shortened))")
                                        }
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(NotifierTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

        case .contacts(let contacts):
            if contacts.isEmpty {
                emptyPayloadCard(title: "No Matching Contacts", systemImage: "person.crop.circle.badge.questionmark")
            } else {
                VStack(spacing: 8) {
                    ForEach(contacts.prefix(6)) { contact in
                        contactCard(contact)
                    }
                }
            }

        case .structuredJSON(let statusCode, let endpoint, let fields, let rawJSON):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let statusCode {
                        StatusPill(title: "HTTP \(statusCode)", color: (200..<300).contains(statusCode) ? .green : .red)
                    }
                    Text(endpoint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    copyButton(rawJSON)
                }

                if !fields.isEmpty {
                    keyValueGrid(fields)
                }
                collapsibleRawSection(rawJSON)
            }

        case .mcpOutput(let serverName, let toolName, let fields, let rawText):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    StatusPill(title: "\(serverName) • \(toolName)", color: .blue, systemImage: "network")
                    Spacer()
                    copyButton(rawText)
                }

                if !fields.isEmpty {
                    keyValueGrid(fields)
                    collapsibleRawSection(rawText)
                } else {
                    rawTextBlock(rawText)
                }
            }

        case .appHandoff(let appName, let url):
            HStack(spacing: 10) {
                Image(systemName: "arrow.up.forward.app.fill")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Handed off to \(appName)")
                        .font(.subheadline.weight(.medium))
                    Text(url.absoluteString)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NotifierTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous))

        case .text(let text):
            rawTextBlock(text)
        }
    }

    private func calendarEventCard(_ event: CalendarEventSummary) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.accentColor)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.subheadline.weight(.medium))
                Text(event.isAllDay
                     ? "\(event.startDate.formatted(date: .abbreviated, time: .omitted)) • All day"
                     : "\(event.startDate.formatted(date: .abbreviated, time: .shortened)) – \(event.endDate.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let location = event.location, !location.isEmpty {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            StatusPill(title: event.calendarTitle, color: .secondary)
        }
        .padding(10)
        .background(NotifierTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous))
    }

    private func contactCard(_ contact: ContactSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(contact.fullName)
                        .font(.subheadline.weight(.semibold))
                    if let org = contact.organization, !org.isEmpty {
                        Text(org)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            HStack(spacing: 8) {
                if let phone = contact.phoneNumbers.first {
                    Button {
                        if let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                            Task { _ = await container.shortcutsService.openURL(url) }
                        }
                    } label: {
                        Label("Call", systemImage: "phone")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        Task { _ = await container.shortcutsService.composeSMS(recipient: phone, body: nil) }
                    } label: {
                        Label("Message", systemImage: "message")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if let email = contact.emails.first {
                    Button {
                        Task { _ = await container.shortcutsService.composeEmail(recipient: email, subject: nil, body: nil) }
                    } label: {
                        Label("Email", systemImage: "envelope")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NotifierTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous))
    }

    private func keyValueGrid(_ fields: [ResponseKeyValue]) -> some View {
        VStack(spacing: 6) {
            ForEach(fields) { field in
                VStack(alignment: .leading, spacing: 2) {
                    Text(field.key)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(field.value)
                        .font(.subheadline)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
                if field.id != fields.last?.id {
                    Divider()
                }
            }
        }
        .padding(10)
        .background(NotifierTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous))
    }

    private func collapsibleRawSection(_ raw: String) -> some View {
        DisclosureGroup("Raw Payload", isExpanded: $showRawOutput) {
            rawTextBlock(raw)
                .padding(.top, 4)
        }
        .font(.caption.weight(.medium))
    }

    private func rawTextBlock(_ text: String) -> some View {
        Text(text)
            .font(.system(.caption, design: .monospaced))
            .textSelection(.enabled)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NotifierTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous))
    }

    private func emptyPayloadCard(title: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NotifierTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.sm, style: .continuous))
    }

    private var followUpStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Follow-Up Actions")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(result.followUps) { followUp in
                        Button {
                            onTriggerFollowUp?(followUp)
                        } label: {
                            Label(followUp.title, systemImage: followUp.systemImage)
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func copyButton(_ text: String) -> some View {
        Button {
            #if canImport(UIKit)
            UIPasteboard.general.string = text
            #endif
            copiedFeedback = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copiedFeedback = false
            }
        } label: {
            Label(copiedFeedback ? "Copied" : "Copy", systemImage: copiedFeedback ? "checkmark" : "doc.on.doc")
                .font(.caption2.weight(.medium))
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
    }
}
