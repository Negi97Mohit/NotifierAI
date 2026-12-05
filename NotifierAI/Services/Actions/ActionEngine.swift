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
    private let restService: RESTAPIService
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
        restService: RESTAPIService = RESTAPIService(),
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
        self.restService = restService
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
        } else if identifier.hasPrefix("rest.") {
            activityKind = .actionExecution
            outcome = await executeRESTAction(request: request, identifier: identifier, fallbackURL: fallbackURL)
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
        let toolDef = mcpClient.discoveredTools[serverID]?.first(where: { $0.name == toolName })
        let serverName = mcpClient.servers.first(where: { $0.id == serverID })?.name ?? request.appName
        let arguments = Self.coerceMCPArguments(request.parameters, tool: toolDef)

        do {
            let callResult = try await mcpClient.callTool(serverID: serverID, toolName: toolName, arguments: arguments)
            let isError = callResult.isError ?? false
            let combined = callResult.combinedText
            var fields: [ResponseKeyValue] = []
            if let data = combined.data(using: .utf8),
               let jsonObj = try? JSONSerialization.jsonObject(with: data) {
                fields = RESTAPIService.extractSummaryFields(from: jsonObj)
            }

            let reminderFollowUp = ActionFollowUp(
                title: "Save as Reminder",
                systemImage: "checklist",
                appID: "apple.reminders",
                appName: "Apple Reminders",
                capability: AppCapability(
                    id: "followup.reminder.\(UUID().uuidString.prefix(6))",
                    title: "Create Reminder",
                    summary: "Save tool output into Apple Reminders.",
                    integrationType: .nativeFramework,
                    actionIdentifier: "native.reminders.create",
                    sensitivity: .standard,
                    requiredPermissions: [.reminders]
                ),
                parameters: [
                    "title": "\(request.appName): \(toolName)",
                    "notes": String(combined.prefix(400))
                ]
            )

            return ActionExecutionResult(
                requestID: request.id,
                status: isError ? .failed : .succeeded,
                title: isError ? "MCP Tool Reported Error" : "Executed \(toolName)",
                detail: isError ? "Tool '\(toolName)' returned isError=true." : "Completed via MCP tools/call on \(serverName).",
                outputPayload: combined,
                responsePayload: .mcpOutput(
                    serverName: serverName,
                    toolName: toolName,
                    fields: fields,
                    rawText: combined
                ),
                followUps: isError ? [] : [reminderFollowUp],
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

    /// Coerces string parameters from SwiftUI/Workflow inputs into typed JSONValue values
    /// matching the MCP tool's JSON Schema (`integer`, `number`, `boolean`, `string`).
    public nonisolated static func coerceMCPArguments(
        _ rawParameters: [String: String],
        tool: MCPToolDefinition?
    ) -> [String: JSONValue] {
        let propertyTypes: [String: String] = Dictionary(
            uniqueKeysWithValues: (tool?.schemaProperties ?? []).map { ($0.name, $0.type.lowercased()) }
        )

        var result: [String: JSONValue] = [:]
        for (key, rawValue) in rawParameters {
            let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            switch propertyTypes[key] {
            case "boolean":
                let lower = trimmed.lowercased()
                if lower == "true" || lower == "1" || lower == "yes" {
                    result[key] = .bool(true)
                } else if lower == "false" || lower == "0" || lower == "no" {
                    result[key] = .bool(false)
                } else {
                    result[key] = .string(rawValue)
                }
            case "integer":
                if let intVal = Int(trimmed) {
                    result[key] = .integer(intVal)
                } else {
                    result[key] = .string(rawValue)
                }
            case "number":
                if let doubleVal = Double(trimmed) {
                    result[key] = .number(doubleVal)
                } else {
                    result[key] = .string(rawValue)
                }
            default:
                result[key] = .string(rawValue)
            }
        }
        return result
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
                let createFollowUp = ActionFollowUp(
                    title: "New Event",
                    systemImage: "calendar.badge.plus",
                    appID: "apple.calendar",
                    appName: "Apple Calendar",
                    capability: AppCapability(
                        id: "followup.cal.create",
                        title: "Create Calendar Event",
                        summary: "Schedule a new event in Apple Calendar.",
                        integrationType: .nativeFramework,
                        actionIdentifier: "native.calendar.create_event",
                        sensitivity: .standard,
                        requiredPermissions: [.calendar]
                    ),
                    parameters: ["title": "Follow-up Event"]
                )
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: "Fetched \(events.count) Event(s)",
                    detail: "Retrieved upcoming events from EventKit.",
                    outputPayload: lines.isEmpty ? "No upcoming events in the next \(days) days." : lines.joined(separator: "\n"),
                    responsePayload: .calendarEvents(events),
                    followUps: [createFollowUp],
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
                let iso = ISO8601DateFormatter().string(from: report.windowStart)
                let scheduleFollowUp = ActionFollowUp(
                    title: report.hasConflicts ? "Schedule Anyway" : "Book This Slot",
                    systemImage: "calendar.badge.plus",
                    appID: "apple.calendar",
                    appName: "Apple Calendar",
                    capability: AppCapability(
                        id: "followup.cal.book",
                        title: "Create Calendar Event",
                        summary: "Save event to Apple Calendar.",
                        integrationType: .nativeFramework,
                        actionIdentifier: "native.calendar.create_event",
                        sensitivity: .standard,
                        requiredPermissions: [.calendar]
                    ),
                    parameters: [
                        "title": request.parameters["title"] ?? "Scheduled Event",
                        "startISO8601": iso,
                        "durationMinutes": "\(duration)"
                    ]
                )
                return ActionExecutionResult(
                    requestID: request.id,
                    status: .succeeded,
                    title: report.hasConflicts ? "Conflicts Detected" : "Window Clear",
                    detail: "Checked EventKit calendar availability.",
                    outputPayload: payload,
                    responsePayload: .conflictReport(report),
                    followUps: [scheduleFollowUp],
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
                    responsePayload: .calendarEvents([created]),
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
                    responsePayload: .reminders(items),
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
                    responsePayload: .reminders([created]),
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
                    responsePayload: .text("Reminder marked complete."),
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
                    responsePayload: .contacts(contacts),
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
        let matchedIntegration = integrationRegistry.integrations(forAppID: request.appID)
            .first(where: { $0.integrationType == .shortcuts && $0.capabilities.contains(where: { $0.id == request.capability.id }) })
        let name = request.parameters["name"] ?? matchedIntegration?.shortcutName ?? request.capability.title
        let input = request.parameters["input"]
        let opened = await shortcutsService.runShortcut(named: name, input: input)
        return ActionExecutionResult(
            requestID: request.id,
            status: opened ? .succeeded : .failed,
            title: opened ? "Launched Shortcut" : "Could Not Launch Shortcut",
            detail: opened
                ? "Invoked Apple Shortcuts for '\(name)'."
                : "iOS could not open shortcuts:// for '\(name)'. Verify the Shortcuts app is installed.",
            responsePayload: opened ? .text("Handed off to Apple Shortcuts ('\(name)').") : nil,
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

        let matchedIntegration = integrationRegistry.integrations(forAppID: request.appID)
            .first(where: { $0.capabilities.contains(where: { $0.id == request.capability.id }) })
        let rawTemplate = request.parameters["url"] ?? matchedIntegration?.endpointURL ?? matchedIntegration?.urlScheme ?? appProfile?.urlScheme ?? ""
        guard let targetURL = shortcutsService.renderURLTemplate(rawTemplate, parameters: request.parameters),
              !rawTemplate.isEmpty else {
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
            responsePayload: opened ? .appHandoff(appName: request.appName, url: targetURL) : nil,
            fallbackURL: targetURL
        )
    }

    private func executeRESTAction(
        request: ActionRequest,
        identifier: String,
        fallbackURL: URL?
    ) async -> ActionExecutionResult {
        var integration: RegisteredIntegration?
        if identifier.hasPrefix("rest.request.") {
            let uuidString = String(identifier.dropFirst("rest.request.".count))
            if let uuid = UUID(uuidString: uuidString) {
                integration = integrationRegistry.customIntegration(id: uuid)
            }
        }

        let endpointTemplate = request.parameters["url"] ?? integration?.endpointURL ?? fallbackURL?.absoluteString ?? ""
        let config = integration?.restConfig ?? RESTEndpointConfig(method: .get)
        let auth = integration?.authRequirement ?? .none

        guard !endpointTemplate.isEmpty else {
            return ActionExecutionResult(
                requestID: request.id,
                status: .unsupported,
                title: "REST Endpoint Not Configured",
                detail: "Provide a valid HTTP(S) endpoint URL on the integration before executing.",
                fallbackURL: fallbackURL
            )
        }

        do {
            let result = try await restService.execute(
                endpointTemplate: endpointTemplate,
                config: config,
                authRequirement: auth,
                parameters: request.parameters
            )
            let reminderFollowUp = ActionFollowUp(
                title: "Save Response Reminder",
                systemImage: "checklist",
                appID: "apple.reminders",
                appName: "Apple Reminders",
                capability: AppCapability(
                    id: "followup.rest.reminder",
                    title: "Create Reminder",
                    summary: "Save REST API output summary to Apple Reminders.",
                    integrationType: .nativeFramework,
                    actionIdentifier: "native.reminders.create",
                    sensitivity: .standard,
                    requiredPermissions: [.reminders]
                ),
                parameters: [
                    "title": "\(request.appName): HTTP \(result.statusCode)",
                    "notes": String(result.prettyBody.prefix(400))
                ]
            )
            return ActionExecutionResult(
                requestID: request.id,
                status: result.isSuccess ? .succeeded : .failed,
                title: "\(result.method.rawValue) HTTP \(result.statusCode)",
                detail: "Executed \(result.method.rawValue) request to \(result.endpointURL).",
                outputPayload: result.prettyBody,
                responsePayload: .structuredJSON(
                    statusCode: result.statusCode,
                    endpoint: result.endpointURL,
                    fields: result.extractedFields,
                    rawJSON: result.prettyBody
                ),
                followUps: result.isSuccess ? [reminderFollowUp] : [],
                fallbackURL: fallbackURL
            )
        } catch {
            return ActionExecutionResult(
                requestID: request.id,
                status: .failed,
                title: "REST Request Failed",
                detail: error.localizedDescription,
                fallbackURL: fallbackURL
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
