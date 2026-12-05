import Foundation
import Observation

/// Central Action Execution Engine independent of Claude or any LLM.
///
/// Pipeline:
/// 1. Receive an `ActionRequest`
/// 2. Identify the target application / integration
/// 3. Verify capability exists and is executable
/// 4. Check system permissions & MCP authentication/connection state
/// 5. Require explicit user confirmation for sensitive/consequential actions
/// 6. Execute via native framework, URL scheme, Shortcut, or MCP `tools/call`
/// 7. Verify execution result (never simulate success)
/// 8. Record an auditable `ActivityLogEntry`
@MainActor
@Observable
public final class ActionEngine {
    public private(set) var activityLog: [ActivityLogEntry] = []
    public private(set) var lastResult: ActionExecutionResult?

    private let discoveryService: AppDiscoveryService
    private let integrationRegistry: IntegrationRegistry
    private let mcpClient: MCPClientService
    private let permissionManager: PermissionManager
    private let calendarService: CalendarService
    private let remindersService: RemindersService
    private let contactsService: ContactsService
    private let shortcutsService: ShortcutsService
    private let store: LocalStore

    public init(
        discoveryService: AppDiscoveryService,
        integrationRegistry: IntegrationRegistry,
        mcpClient: MCPClientService,
        permissionManager: PermissionManager,
        calendarService: CalendarService,
        remindersService: RemindersService,
        contactsService: ContactsService,
        shortcutsService: ShortcutsService,
        store: LocalStore
    ) {
        self.discoveryService = discoveryService
        self.integrationRegistry = integrationRegistry
        self.mcpClient = mcpClient
        self.permissionManager = permissionManager
        self.calendarService = calendarService
        self.remindersService = remindersService
        self.contactsService = contactsService
        self.shortcutsService = shortcutsService
        self.store = store
        self.activityLog = store.loadActivityEntries()
    }

    public func requiresConfirmation(for request: ActionRequest) -> Bool {
        request.capability.sensitivity != .readOnly
    }

    public func refreshActivityLog() {
        activityLog = store.loadActivityEntries()
    }

    public func clearActivityLog() {
        store.clearActivityEntries()
        activityLog = []
    }

    public func logCustomActivity(
        kind: ActivityKind,
        title: String,
        subtitle: String,
        status: ExecutionOutcomeStatus,
        detail: String,
        appName: String? = nil
    ) {
        let entry = ActivityLogEntry(
            kind: kind,
            title: title,
            subtitle: subtitle,
            status: status,
            detail: detail,
            appName: appName
        )
        store.saveActivityEntry(entry)
        activityLog.insert(entry, at: 0)
    }

    /// Executes an `ActionRequest` through the full 8-step verification and execution pipeline.
    public func execute(_ request: ActionRequest) async -> ActionExecutionResult {
        integrationRegistry.rebuildRegistry()
        let appProfile = discoveryService.app(withID: request.appID)
        let fallbackURL = appProfile?.urlScheme.flatMap { URL(string: $0) }

        // Step 3: Check capability exists and is actually backed by an integration
        guard request.capability.isVerifiedExecutable else {
            let result = ActionExecutionResult(
                requestID: request.id,
                status: .unsupported,
                title: "Action Unavailable",
                detail: "'\(request.capability.title)' has no active integration or verified execution mechanism on \(request.appName). Connect a compatible MCP server or Shortcut, or open the app directly.",
                fallbackURL: fallbackURL
            )
            record(request: request, result: result, kind: .actionExecution)
            return result
        }

        // Step 4: Verify required iOS permissions upfront
        for scope in request.capability.requiredPermissions {
            let state = permissionManager.state(for: scope)
            if state == .denied || state == .restricted {
                let result = ActionExecutionResult(
                    requestID: request.id,
                    status: .permissionDenied,
                    title: "\(scope.rawValue) Permission Required",
                    detail: "\(scope.rawValue) access is \(state.rawValue). Enable it in iOS Settings before running '\(request.capability.title)'.",
                    fallbackURL: fallbackURL
                )
                record(request: request, result: result, kind: .nativeIntegration)
                return result
            }
        }

        // Step 6 & 7: Execute and verify
        let identifier = request.capability.actionIdentifier
        let outcome: ActionExecutionResult
        let activityKind: ActivityKind

        if identifier.hasPrefix("mcp.tool.") {
            activityKind = .mcpToolCall
            outcome = await executeMCPAction(request: request, identifier: identifier, fallbackURL: fallbackURL)
        } else if identifier.hasPrefix("native.") {
            activityKind = .nativeIntegration
            outcome = await executeNativeAction(request: request, identifier: identifier, fallbackURL: fallbackURL)
        } else if identifier == "shortcuts.run" {
            activityKind = .actionExecution
            outcome = await executeShortcutAction(request: request, fallbackURL: fallbackURL)
        } else if identifier.hasPrefix("url.") {
            activityKind = .actionExecution
            outcome = await executeURLAction(request: request, identifier: identifier, appProfile: appProfile)
        } else if identifier == "rest.get" {
            activityKind = .actionExecution
            outcome = await executeRESTProbe(request: request, fallbackURL: fallbackURL)
        } else {
            activityKind = .actionExecution
            outcome = ActionExecutionResult(
                requestID: request.id,
                status: .unsupported,
                title: "Unsupported Action Handler",
                detail: "No verified handler exists for '\(identifier)'.",
                fallbackURL: fallbackURL
            )
        }

        record(request: request, result: outcome, kind: activityKind)
        return outcome
    }

    // MARK: - Execution Backends

    private func executeMCPAction(
        request: ActionRequest,
        identifier: String,
        fallbackURL: URL?
    ) async -> ActionExecutionResult {
        // Format: mcp.tool.<UUID>.<toolName>
        let prefix = "mcp.tool."
        let remainder = String(identifier.dropFirst(prefix.count))
        guard let dotIndex = remainder.firstIndex(of: "."),
              let serverID = UUID(uuidString: String(remainder[..<dotIndex])) else {
            return ActionExecutionResult(
                requestID: request.id,
                status: .failed,
                title: "Invalid MCP Tool Reference",
                detail: "Malformed MCP action identifier '\(identifier)'.",
                fallbackURL: fallbackURL
            )
        }
        let toolName = String(remainder[remainder.index(after: dotIndex)...])

        let arguments: [String: JSONValue] = request.parameters.mapValues { .string($0) }
        do {
            let callResult = try await mcpClient.callTool(serverID: serverID, toolName: toolName, arguments: arguments)
            let isError = callResult.isError ?? false
            return ActionExecutionResult(
                requestID: request.id,
                status: isError ? .failed : .succeeded,
                title: isError ? "MCP Tool Reported Error" : "Executed \(toolName)",
                detail: isError ? "Tool '\(toolName)' returned isError=true." : "Completed via MCP tools/call.",
                outputPayload: callResult.combinedText,
                fallbackURL: fallbackURL
            )
        } catch {
            return ActionExecutionResult(
                requestID: request.id,
                status: .failed,
                title: "MCP Execution Failed",
                detail: error.localizedDescription,
                fallbackURL: fallbackURL
            )
        }
    }

    private func executeNativeAction(
        request: ActionRequest,
        identifier: String,
        fallbackURL: URL?
    ) async -> ActionExecutionResult {
        do {
            switch identifier {
            case "native.calendar.list_events":
                let days = Int(request.parameters["daysAhead"] ?? "14") ?? 14
                let events = try await calendarService.fetchUpcomingEvents(daysAhead: days)
                let lines = events.prefix(8).map { "• \($0.title) — \($0.startDate.formatted(date: .abbreviated, time: .shortened))" }
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: "Fetched \(events.count) Event(s)",
                    detail: "Retrieved upcoming events from EventKit.",
                    outputPayload: lines.isEmpty ? "No upcoming events in the next \(days) days." : lines.joined(separator: "\n"),
                    fallbackURL: fallbackURL
                )

            case "native.calendar.check_conflicts":
                let date = parseISO8601(request.parameters["startISO8601"]) ?? Date().addingTimeInterval(3600)
                let duration = Int(request.parameters["durationMinutes"] ?? "60") ?? 60
                let report = try await calendarService.checkConflicts(startDate: date, durationMinutes: duration)
                let payload: String
                if report.hasConflicts {
                    payload = "Found \(report.conflictingEvents.count) overlapping event(s):\n" +
                        report.conflictingEvents.map { "• \($0.title) (\($0.startDate.formatted(date: .omitted, time: .shortened)))" }.joined(separator: "\n")
                } else {
                    payload = "No scheduling conflicts found between \(report.windowStart.formatted(date: .abbreviated, time: .shortened)) and \(report.windowEnd.formatted(date: .omitted, time: .shortened))."
                }
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: report.hasConflicts ? "Conflicts Detected" : "Window Clear",
                    detail: "Checked EventKit calendar availability.",
                    outputPayload: payload,
                    fallbackURL: fallbackURL
                )

            case "native.calendar.create_event":
                let title = request.parameters["title"] ?? "NotifierAI Event"
                let start = parseISO8601(request.parameters["startISO8601"]) ?? Date().addingTimeInterval(3600)
                let duration = Int(request.parameters["durationMinutes"] ?? "60") ?? 60
                let created = try await calendarService.createEvent(
                    title: title,
                    startDate: start,
                    durationMinutes: duration,
                    notes: request.parameters["notes"]
                )
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: "Calendar Event Created",
                    detail: "Saved '\(created.title)' to \(created.calendarTitle).",
                    outputPayload: "Starts: \(created.startDate.formatted(date: .abbreviated, time: .shortened))",
                    fallbackURL: fallbackURL
                )

            case "native.reminders.list":
                let items = try await remindersService.fetchIncompleteReminders()
                let lines = items.prefix(10).map { "• \($0.title) [\($0.listTitle)]" }
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: "Fetched \(items.count) Reminder(s)",
                    detail: "Retrieved incomplete tasks from EventKit.",
                    outputPayload: lines.isEmpty ? "No incomplete reminders." : lines.joined(separator: "\n"),
                    fallbackURL: fallbackURL
                )

            case "native.reminders.create":
                let title = request.parameters["title"] ?? "NotifierAI Follow-up"
                let due = parseISO8601(request.parameters["dueISO8601"])
                let created = try await remindersService.createReminder(
                    title: title,
                    dueDate: due,
                    notes: request.parameters["notes"]
                )
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: "Reminder Saved",
                    detail: "Added '\(created.title)' to \(created.listTitle).",
                    outputPayload: created.dueDate.map { "Due: \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "No due date set.",
                    fallbackURL: fallbackURL
                )

            case "native.reminders.complete":
                guard let id = request.parameters["reminderID"], !id.isEmpty else {
                    return ActionExecutionResult(
                        requestID: request.id,
                        status: .failed,
                        title: "Missing Reminder ID",
                        detail: "Select a reminder before marking it complete.",
                        fallbackURL: fallbackURL
                    )
                }
                try await remindersService.setCompleted(true, reminderID: id)
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: "Reminder Completed",
                    detail: "Marked reminder complete in EventKit.",
                    fallbackURL: fallbackURL
                )

            case "native.contacts.search":
                let query = request.parameters["query"] ?? ""
                let contacts = try await contactsService.searchContacts(query: query)
                let lines = contacts.prefix(8).map { "• \($0.fullName)\($0.emails.first.map { " (\($0))" } ?? "")" }
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: "Found \(contacts.count) Contact(s)",
                    detail: "Queried Apple Contacts framework.",
                    outputPayload: lines.isEmpty ? "No matching contacts found." : lines.joined(separator: "\n"),
                    fallbackURL: fallbackURL
                )

            default:
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .unsupported,
                    title: "Unknown Native Capability",
                    detail: "Native handler '\(identifier)' is not implemented.",
                    fallbackURL: fallbackURL
                )
            }
        } catch {
            return ActionExecutionResult(
                requestID: request.id,
                status: .failed,
                title: "Native Integration Error",
                detail: error.localizedDescription,
                fallbackURL: fallbackURL
            )
        }
    }

    private func executeShortcutAction(request: ActionRequest, fallbackURL: URL?) async -> ActionExecutionResult {
        let name = request.parameters["name"] ?? request.capability.title
        let input = request.parameters["input"]
        let opened = await shortcutsService.runShortcut(named: name, input: input)
        return ActionExecutionResult(
            requestID: request.id,
            status: opened ? .succeeded : .failed,
            title: opened ? "Launched Shortcut" : "Could Not Launch Shortcut",
            detail: opened
                ? "Invoked Apple Shortcuts for '\(name)'."
                : "iOS could not open shortcuts:// for '\(name)'. Verify the Shortcuts app is installed.",
            fallbackURL: fallbackURL
        )
    }

    private func executeURLAction(
        request: ActionRequest,
        identifier: String,
        appProfile: AppProfile?
    ) async -> ActionExecutionResult {
        if identifier == "url.compose_email" {
            let ok = await shortcutsService.composeEmail(
                recipient: request.parameters["recipient"],
                subject: request.parameters["subject"],
                body: request.parameters["body"]
            )
            return ActionExecutionResult(
                requestID: request.id,
                status: ok ? .succeeded : .failed,
                title: ok ? "Opened Mail Composer" : "Mail Unavailable",
                detail: ok ? "Launched mailto: composer." : "No mail client is configured to handle mailto: on this device."
            )
        }

        if identifier == "url.compose_sms" {
            let ok = await shortcutsService.composeSMS(
                recipient: request.parameters["recipient"],
                body: request.parameters["body"]
            )
            return ActionExecutionResult(
                requestID: request.id,
                status: ok ? .succeeded : .failed,
                title: ok ? "Opened Messages" : "Messages Unavailable",
                detail: ok ? "Launched sms: composer." : "Device cannot open sms: URL scheme."
            )
        }

        let targetString = request.parameters["url"] ?? appProfile?.urlScheme ?? ""
        guard let targetURL = URL(string: targetString), !targetString.isEmpty else {
            return ActionExecutionResult(
                requestID: request.id,
                status: .unsupported,
                title: "No Valid URL Scheme",
                detail: "\(request.appName) does not have a valid URL or scheme configured."
            )
        }

        let opened = await shortcutsService.openURL(targetURL)
        return ActionExecutionResult(
            requestID: request.id,
            status: opened ? .succeeded : .failed,
            title: opened ? "Opened \(request.appName)" : "App Not Installed or Blocked",
            detail: opened
                ? "Handed off to \(targetURL.absoluteString)."
                : "iOS could not open \(targetURL.absoluteString). The application may not be installed on this device.",
            fallbackURL: targetURL
        )
    }

    private func executeRESTProbe(request: ActionRequest, fallbackURL: URL?) async -> ActionExecutionResult {
        guard let urlStr = request.parameters["url"] ?? fallbackURL?.absoluteString,
              let url = URL(string: urlStr),
              url.scheme?.hasPrefix("http") == true else {
            return ActionExecutionResult(
                requestID: request.id,
                status: .unsupported,
                title: "REST Endpoint Not Configured",
                detail: "Provide a valid HTTP(S) endpoint URL on the integration before executing.",
                fallbackURL: fallbackURL
            )
        }

        do {
            var urlReq = URLRequest(url: url)
            urlReq.httpMethod = "GET"
            urlReq.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: urlReq)
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            let preview = String(data: data.prefix(800), encoding: .utf8) ?? "(Binary response)"
            return ActionExecutionResult(
                requestID: request.id,
                status: (200..<300).contains(statusCode) ? .succeeded : .failed,
                title: "HTTP \(statusCode)",
                detail: "Executed GET request to \(url.host ?? url.absoluteString).",
                outputPayload: preview
            )
        } catch {
            return ActionExecutionResult(
                requestID: request.id,
                status: .failed,
                title: "REST Request Failed",
                detail: error.localizedDescription
            )
        }
    }

    private func record(request: ActionRequest, result: ActionExecutionResult, kind: ActivityKind) {
        self.lastResult = result
        let entry = ActivityLogEntry(
            kind: kind,
            title: "\(request.capability.title) — \(result.status.rawValue)",
            subtitle: result.title,
            status: result.status,
            detail: [result.detail, result.outputPayload].compactMap { $0 }.joined(separator: "\n\n"),
            appName: request.appName
        )
        store.saveActivityEntry(entry)
        activityLog.insert(entry, at: 0)
    }

    private func parseISO8601(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return ISO8601DateFormatter().date(from: raw)
    }
}
