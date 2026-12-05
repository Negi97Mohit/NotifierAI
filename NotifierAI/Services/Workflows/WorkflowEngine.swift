import Foundation
import Observation

/// Orchestrates contextual and user-created multi-step workflows across native iOS frameworks,
/// connected MCP servers, REST APIs, Shortcuts, and URL schemes.
@MainActor
@Observable
public final class WorkflowEngine {
    public private(set) var savedWorkflows: [WorkflowPlan] = []
    public private(set) var activePlan: WorkflowPlan?
    public private(set) var stepStates: [WorkflowStepExecutionState] = []
    public private(set) var isRunning: Bool = false
    public private(set) var awaitingApprovalIndex: Int?

    private let store: LocalStore
    private let actionEngine: ActionEngine
    private let integrationRegistry: IntegrationRegistry
    private let discoveryService: AppDiscoveryService
    private var stepOutputs: [Int: String] = [:]

    public init(
        store: LocalStore,
        actionEngine: ActionEngine,
        integrationRegistry: IntegrationRegistry,
        discoveryService: AppDiscoveryService
    ) {
        self.store = store
        self.actionEngine = actionEngine
        self.integrationRegistry = integrationRegistry
        self.discoveryService = discoveryService
        loadSavedWorkflows()
    }

    public func loadSavedWorkflows() {
        let persisted = store.loadWorkflows()
        if persisted.isEmpty {
            savedWorkflows = Self.starterWorkflows()
        } else {
            savedWorkflows = persisted
        }
    }

    public func saveCustomWorkflow(_ plan: WorkflowPlan) {
        var copy = plan
        copy.isCustomSaved = true
        store.saveWorkflow(copy)
        savedWorkflows = store.loadWorkflows()
        if savedWorkflows.isEmpty {
            savedWorkflows = Self.starterWorkflows()
        }
    }

    public func deleteWorkflow(id: UUID) {
        store.deleteWorkflow(id: id)
        let persisted = store.loadWorkflows()
        savedWorkflows = persisted.isEmpty ? Self.starterWorkflows() : persisted
    }

    // MARK: - Contextual Multi-Step Plan Generation

    /// Builds tailored multi-step workflows from a notification's local analysis + currently active integrations.
    public func contextualWorkflows(for notification: IngestedNotification) -> [WorkflowPlan] {
        integrationRegistry.rebuildRegistry()
        guard let analysis = notification.analysis else { return [] }

        var plans: [WorkflowPlan] = []
        let entities = analysis.entities
        let firstDateISO = entities.first(where: { $0.kind == .date })?.normalizedISO8601
            ?? ISO8601DateFormatter().string(from: Date().addingTimeInterval(3600))
        let flightCode = entities.first(where: { $0.kind == .flightCode })?.value
        let trackingCode = entities.first(where: { $0.kind == .trackingCode })?.value
        let amount = entities.first(where: { $0.kind == .amount })?.value
        let person = entities.first(where: { $0.kind == .person })?.value
        let extractedURL = entities.first(where: { $0.kind == .url })?.value

        switch analysis.detectedIntent {
        case .trackFlight:
            var steps: [WorkflowStepDefinition] = []
            if let mcpFlight = findMCPCapability(named: "lookup_flight_status") {
                steps.append(WorkflowStepDefinition(
                    title: "Lookup Flight Status",
                    subtitle: "Query connected MCP server for \(flightCode ?? "flight")",
                    appID: mcpFlight.appID,
                    appName: mcpFlight.appName,
                    capability: mcpFlight.capability,
                    parameters: ["flight_number": flightCode ?? "BA402"]
                ))
            }
            steps.append(WorkflowStepDefinition(
                title: "Check Calendar Window",
                subtitle: "Verify no overlapping events around departure",
                appID: "apple.calendar",
                appName: "Apple Calendar",
                capability: calendarConflictCapability(),
                parameters: [
                    "title": notification.title,
                    "startISO8601": firstDateISO,
                    "durationMinutes": "90"
                ]
            ))
            steps.append(WorkflowStepDefinition(
                title: "Save Travel Reminder",
                subtitle: "Attach flight details and check-in note to Reminders",
                appID: "apple.reminders",
                appName: "Apple Reminders",
                capability: remindersCreateCapability(),
                parameters: [
                    "title": "Flight \(flightCode ?? notification.sourceAppName) — Check-in",
                    "dueISO8601": firstDateISO,
                    "notes": "{{prev.output}}"
                ]
            ))
            plans.append(WorkflowPlan(
                title: "Flight Triage & Schedule",
                summary: "Verify flight status, check calendar conflicts, and create a travel reminder.",
                category: .travel,
                iconSymbol: "airplane.departure",
                steps: steps
            ))

        case .trackDelivery, .trackShoppingOrder:
            var steps: [WorkflowStepDefinition] = []
            if let mcpTrack = findMCPCapability(named: "track_shipment") {
                steps.append(WorkflowStepDefinition(
                    title: "Track Shipment via MCP",
                    subtitle: "Fetch live status for \(trackingCode ?? "order")",
                    appID: mcpTrack.appID,
                    appName: mcpTrack.appName,
                    capability: mcpTrack.capability,
                    parameters: ["tracking_number": trackingCode ?? "#ORD-4821"]
                ))
            }
            steps.append(WorkflowStepDefinition(
                title: "Create Delivery Reminder",
                subtitle: "Save tracking summary to Apple Reminders",
                appID: "apple.reminders",
                appName: "Apple Reminders",
                capability: remindersCreateCapability(),
                parameters: [
                    "title": "Track \(notification.sourceAppName) \(trackingCode ?? "Order")",
                    "dueISO8601": firstDateISO,
                    "notes": "{{prev.output}}"
                ]
            ))
            if let url = extractedURL {
                steps.append(WorkflowStepDefinition(
                    title: "Open Tracking Link",
                    subtitle: "Hand off to tracking page or app",
                    appID: matchingAppID(for: notification.sourceAppName) ?? "app.amazon",
                    appName: notification.sourceAppName,
                    capability: urlOpenCapability(title: "Open Tracking URL"),
                    parameters: ["url": url]
                ))
            }
            plans.append(WorkflowPlan(
                title: "Order & Delivery Follow-Up",
                summary: "Check shipment state, save a reminder with output, and open the tracking link.",
                category: analysis.category,
                iconSymbol: "shippingbox.fill",
                steps: steps
            ))

        case .scheduleMeeting:
            var steps: [WorkflowStepDefinition] = []
            if let person {
                steps.append(WorkflowStepDefinition(
                    title: "Lookup Contact",
                    subtitle: "Find \(person) in Apple Contacts",
                    appID: "apple.contacts",
                    appName: "Apple Contacts",
                    capability: contactsSearchCapability(),
                    parameters: ["query": person]
                ))
            }
            steps.append(WorkflowStepDefinition(
                title: "Check Scheduling Conflicts",
                subtitle: "Inspect EventKit for overlaps",
                appID: "apple.calendar",
                appName: "Apple Calendar",
                capability: calendarConflictCapability(),
                parameters: [
                    "title": notification.title,
                    "startISO8601": firstDateISO,
                    "durationMinutes": "60"
                ]
            ))
            steps.append(WorkflowStepDefinition(
                title: "Create Calendar Event",
                subtitle: "Book time slot in Apple Calendar",
                appID: "apple.calendar",
                appName: "Apple Calendar",
                capability: calendarCreateCapability(),
                parameters: [
                    "title": notification.title,
                    "startISO8601": firstDateISO,
                    "durationMinutes": "60",
                    "notes": notification.body
                ]
            ))
            plans.append(WorkflowPlan(
                title: "Meeting Conflict Check & Book",
                summary: "Look up attendees, check calendar availability, and save the event.",
                category: .productivity,
                iconSymbol: "calendar.badge.clock",
                steps: steps
            ))

        case .verifyPayment, .reviewSubscription:
            var steps: [WorkflowStepDefinition] = []
            let toolName = analysis.detectedIntent == .reviewSubscription ? "audit_subscription" : "parse_receipt_summary"
            if let mcpTool = findMCPCapability(named: toolName) {
                let paramKey = toolName == "audit_subscription" ? "service_name" : "raw_text"
                let paramVal = toolName == "audit_subscription" ? notification.sourceAppName : "\(notification.title) — \(notification.body)"
                steps.append(WorkflowStepDefinition(
                    title: mcpTool.capability.title,
                    subtitle: "Inspect details via connected MCP server",
                    appID: mcpTool.appID,
                    appName: mcpTool.appName,
                    capability: mcpTool.capability,
                    parameters: [paramKey: paramVal]
                ))
            }
            steps.append(WorkflowStepDefinition(
                title: "Save Financial Follow-Up",
                subtitle: "Record \(amount ?? "transaction") check in Apple Reminders",
                appID: "apple.reminders",
                appName: "Apple Reminders",
                capability: remindersCreateCapability(),
                parameters: [
                    "title": "Review \(notification.sourceAppName) \(amount ?? "Charge")",
                    "dueISO8601": firstDateISO,
                    "notes": "{{prev.output}}"
                ]
            ))
            plans.append(WorkflowPlan(
                title: "Finance Audit & Reminder",
                summary: "Verify charge or subscription via MCP and log a review reminder.",
                category: .finance,
                iconSymbol: "creditcard.and.123",
                steps: steps
            ))

        default:
            break
        }

        // Universal Triage workflow available for every notification
        let triageSteps: [WorkflowStepDefinition] = [
            WorkflowStepDefinition(
                title: "Check Next 24h Schedule",
                subtitle: "Read upcoming EventKit events for context",
                appID: "apple.calendar",
                appName: "Apple Calendar",
                capability: calendarListCapability(),
                parameters: ["daysAhead": "2"]
            ),
            WorkflowStepDefinition(
                title: "Create Actionable Reminder",
                subtitle: "Save '\(notification.title)' with extracted details",
                appID: "apple.reminders",
                appName: "Apple Reminders",
                capability: remindersCreateCapability(),
                parameters: [
                    "title": "\(notification.sourceAppName): \(notification.title)",
                    "dueISO8601": firstDateISO,
                    "notes": notification.body
                ]
            )
        ]
        plans.append(WorkflowPlan(
            title: "Schedule Check & Follow-Up",
            summary: "Review your immediate calendar and save a follow-up reminder.",
            category: analysis.category,
            iconSymbol: "checklist.checked",
            steps: triageSteps
        ))

        return plans
    }

    // MARK: - Execution Runner

    public func prepareSession(plan: WorkflowPlan) {
        activePlan = plan
        stepOutputs = [:]
        awaitingApprovalIndex = nil
        isRunning = false
        stepStates = plan.steps.map { step in
            WorkflowStepExecutionState(
                step: step,
                status: step.isEnabled ? .pending : .skipped
            )
        }
    }

    public func updateStepEnabled(_ enabled: Bool, at index: Int) {
        guard stepStates.indices.contains(index), !isRunning else { return }
        var updatedStep = stepStates[index].step
        updatedStep.isEnabled = enabled
        stepStates[index] = WorkflowStepExecutionState(
            step: updatedStep,
            status: enabled ? .pending : .skipped,
            result: nil
        )
    }

    public func updateStepParameter(key: String, value: String, at index: Int) {
        guard stepStates.indices.contains(index), !isRunning else { return }
        var updatedStep = stepStates[index].step
        updatedStep.parameters[key] = value
        stepStates[index] = WorkflowStepExecutionState(
            step: updatedStep,
            status: stepStates[index].status,
            result: stepStates[index].result
        )
    }

    public func startExecution() async {
        guard !stepStates.isEmpty else { return }
        isRunning = true
        awaitingApprovalIndex = nil
        await runFromIndex(0)
    }

    public func approveCurrentStep() async {
        guard let idx = awaitingApprovalIndex else { return }
        awaitingApprovalIndex = nil
        await executeStep(at: idx, bypassedApproval: true)
        if !isRunning { return }
        await runFromIndex(idx + 1)
    }

    public func skipCurrentStep() async {
        guard let idx = awaitingApprovalIndex else { return }
        awaitingApprovalIndex = nil
        stepStates[idx].status = .skipped
        await runFromIndex(idx + 1)
    }

    private func runFromIndex(_ startIndex: Int) async {
        for index in startIndex..<stepStates.count {
            let state = stepStates[index]
            if !state.step.isEnabled || state.status == .skipped {
                stepStates[index].status = .skipped
                continue
            }

            let resolvedParams = resolveTemplateParameters(state.step.parameters, currentIndex: index)
            let request = ActionRequest(
                appID: state.step.appID,
                appName: state.step.appName,
                capability: state.step.capability,
                parameters: resolvedParams,
                sourceDescription: "Workflow: \(activePlan?.title ?? "Task")"
            )

            if actionEngine.requiresConfirmation(for: request) {
                stepStates[index].status = .awaitingApproval
                awaitingApprovalIndex = index
                return
            }

            await executeStep(at: index, bypassedApproval: false)
            if !isRunning {
                return
            }
        }

        finishSession()
    }

    private func executeStep(at index: Int, bypassedApproval _: Bool) async {
        guard stepStates.indices.contains(index) else { return }
        stepStates[index].status = .running
        let step = stepStates[index].step
        let resolvedParams = resolveTemplateParameters(step.parameters, currentIndex: index)

        let request = ActionRequest(
            appID: step.appID,
            appName: step.appName,
            capability: step.capability,
            parameters: resolvedParams,
            sourceDescription: "Workflow: \(activePlan?.title ?? "Task")"
        )

        let outcome = await actionEngine.execute(request)
        stepStates[index].result = outcome

        if outcome.status == .succeeded {
            stepStates[index].status = .succeeded
            if let text = outcome.outputPayload, !text.isEmpty {
                stepOutputs[index] = text
            } else {
                stepOutputs[index] = outcome.detail
            }
        } else {
            stepStates[index].status = .failed
            if step.stopOnFailure {
                for downstream in (index + 1)..<stepStates.count where stepStates[downstream].status == .pending {
                    stepStates[downstream].status = .skipped
                }
                finishSession()
            }
        }
    }

    private func finishSession() {
        isRunning = false
        awaitingApprovalIndex = nil
        if let plan = activePlan {
            let completedCount = stepStates.filter { $0.status == .succeeded }.count
            let failedCount = stepStates.filter { $0.status == .failed }.count
            let status: ExecutionOutcomeStatus = failedCount == 0 ? .succeeded : (completedCount > 0 ? .succeeded : .failed)
            actionEngine.logCustomActivity(
                kind: .actionExecution,
                title: "Workflow: \(plan.title)",
                subtitle: "\(completedCount) succeeded, \(failedCount) failed",
                status: status,
                detail: stepStates.map { "• \($0.step.title): \($0.status.rawValue)" }.joined(separator: "\n")
            )
        }
    }

    public func resolveTemplateParameters(_ params: [String: String], currentIndex: Int) -> [String: String] {
        let prevOutput = (0..<currentIndex).reversed().compactMap { stepOutputs[$0] }.first ?? ""
        var resolved: [String: String] = [:]
        for (key, value) in params {
            var next = value.replacingOccurrences(of: "{{prev.output}}", with: prevOutput)
            for (idx, out) in stepOutputs {
                next = next.replacingOccurrences(of: "{{step.\(idx + 1).output}}", with: out)
            }
            resolved[key] = next
        }
        return resolved
    }

    // MARK: - Helpers & Starter Workflows

    private func findMCPCapability(named toolName: String) -> (appID: String, appName: String, capability: AppCapability)? {
        for item in integrationRegistry.allExecutableCapabilities() {
            if item.capability.integrationType == .mcp &&
                item.capability.actionIdentifier.hasSuffix(".\(toolName)") {
                return item
            }
        }
        return nil
    }

    private func matchingAppID(for sourceAppName: String) -> String? {
        let lower = sourceAppName.lowercased()
        return discoveryService.apps.first(where: { $0.name.lowercased().contains(lower) })?.id
    }

    private func calendarListCapability() -> AppCapability {
        AppCapability(
            id: "wf.calendar.list",
            title: "Read Upcoming Events",
            summary: "Fetch upcoming EventKit events.",
            integrationType: .nativeFramework,
            actionIdentifier: "native.calendar.list_events",
            sensitivity: .readOnly,
            requiredPermissions: [.calendar],
            parameterHints: ["daysAhead"]
        )
    }

    private func calendarConflictCapability() -> AppCapability {
        AppCapability(
            id: "wf.calendar.conflicts",
            title: "Check Scheduling Conflicts",
            summary: "Check EventKit for overlapping events.",
            integrationType: .nativeFramework,
            actionIdentifier: "native.calendar.check_conflicts",
            sensitivity: .readOnly,
            requiredPermissions: [.calendar],
            parameterHints: ["startISO8601", "durationMinutes"]
        )
    }

    private func calendarCreateCapability() -> AppCapability {
        AppCapability(
            id: "wf.calendar.create",
            title: "Create Calendar Event",
            summary: "Create an event in Apple Calendar.",
            integrationType: .nativeFramework,
            actionIdentifier: "native.calendar.create_event",
            sensitivity: .standard,
            requiredPermissions: [.calendar],
            parameterHints: ["title", "startISO8601", "durationMinutes", "notes"]
        )
    }

    private func remindersListCapability() -> AppCapability {
        AppCapability(
            id: "wf.reminders.list",
            title: "Read Incomplete Reminders",
            summary: "Fetch incomplete tasks from EventKit.",
            integrationType: .nativeFramework,
            actionIdentifier: "native.reminders.list",
            sensitivity: .readOnly,
            requiredPermissions: [.reminders]
        )
    }

    private func remindersCreateCapability() -> AppCapability {
        AppCapability(
            id: "wf.reminders.create",
            title: "Create Reminder",
            summary: "Add a follow-up reminder in EventKit.",
            integrationType: .nativeFramework,
            actionIdentifier: "native.reminders.create",
            sensitivity: .standard,
            requiredPermissions: [.reminders],
            parameterHints: ["title", "dueISO8601", "notes"]
        )
    }

    private func contactsSearchCapability() -> AppCapability {
        AppCapability(
            id: "wf.contacts.search",
            title: "Search Contacts",
            summary: "Look up contact details in Apple Contacts.",
            integrationType: .nativeFramework,
            actionIdentifier: "native.contacts.search",
            sensitivity: .readOnly,
            requiredPermissions: [.contacts],
            parameterHints: ["query"]
        )
    }

    private func urlOpenCapability(title: String) -> AppCapability {
        AppCapability(
            id: "wf.url.open",
            title: title,
            summary: "Open target link or application.",
            integrationType: .urlScheme,
            actionIdentifier: "url.open",
            sensitivity: .readOnly,
            parameterHints: ["url"]
        )
    }

    public static func starterWorkflows() -> [WorkflowPlan] {
        [
            WorkflowPlan(
                title: "Daily Agenda & Tasks Brief",
                summary: "Pull your next 7 days of Apple Calendar events alongside incomplete Apple Reminders.",
                category: .productivity,
                iconSymbol: "sun.max",
                steps: [
                    WorkflowStepDefinition(
                        title: "Fetch Upcoming Events",
                        subtitle: "Read next 7 days from EventKit Calendar",
                        appID: "apple.calendar",
                        appName: "Apple Calendar",
                        capability: AppCapability(
                            id: "starter.cal.list",
                            title: "Read Upcoming Events",
                            summary: "Fetch upcoming EventKit events.",
                            integrationType: .nativeFramework,
                            actionIdentifier: "native.calendar.list_events",
                            sensitivity: .readOnly,
                            requiredPermissions: [.calendar],
                            parameterHints: ["daysAhead"]
                        ),
                        parameters: ["daysAhead": "7"]
                    ),
                    WorkflowStepDefinition(
                        title: "Fetch Open Reminders",
                        subtitle: "Load incomplete tasks from EventKit Reminders",
                        appID: "apple.reminders",
                        appName: "Apple Reminders",
                        capability: AppCapability(
                            id: "starter.rem.list",
                            title: "Read Upcoming Reminders",
                            summary: "Fetch incomplete reminders.",
                            integrationType: .nativeFramework,
                            actionIdentifier: "native.reminders.list",
                            sensitivity: .readOnly,
                            requiredPermissions: [.reminders]
                        )
                    )
                ]
            ),
            WorkflowPlan(
                title: "Contact & Meeting Prep",
                summary: "Look up a person in Contacts, verify your calendar slot, and create a prep reminder.",
                category: .communication,
                iconSymbol: "person.crop.circle.badge.checkmark",
                steps: [
                    WorkflowStepDefinition(
                        title: "Lookup Contact",
                        subtitle: "Search Apple Contacts",
                        appID: "apple.contacts",
                        appName: "Apple Contacts",
                        capability: AppCapability(
                            id: "starter.contacts.search",
                            title: "Search Contacts",
                            summary: "Search Apple Contacts.",
                            integrationType: .nativeFramework,
                            actionIdentifier: "native.contacts.search",
                            sensitivity: .readOnly,
                            requiredPermissions: [.contacts],
                            parameterHints: ["query"]
                        ),
                        parameters: ["query": ""]
                    ),
                    WorkflowStepDefinition(
                        title: "Check Availability",
                        subtitle: "Check Calendar conflicts for the next hour",
                        appID: "apple.calendar",
                        appName: "Apple Calendar",
                        capability: AppCapability(
                            id: "starter.cal.conflicts",
                            title: "Check Scheduling Conflicts",
                            summary: "Check EventKit availability.",
                            integrationType: .nativeFramework,
                            actionIdentifier: "native.calendar.check_conflicts",
                            sensitivity: .readOnly,
                            requiredPermissions: [.calendar],
                            parameterHints: ["startISO8601", "durationMinutes"]
                        ),
                        parameters: ["durationMinutes": "60"]
                    ),
                    WorkflowStepDefinition(
                        title: "Create Prep Reminder",
                        subtitle: "Save follow-up task with lookup context",
                        appID: "apple.reminders",
                        appName: "Apple Reminders",
                        capability: AppCapability(
                            id: "starter.rem.create",
                            title: "Create Reminder",
                            summary: "Create a reminder in EventKit.",
                            integrationType: .nativeFramework,
                            actionIdentifier: "native.reminders.create",
                            sensitivity: .standard,
                            requiredPermissions: [.reminders],
                            parameterHints: ["title", "notes"]
                        ),
                        parameters: [
                            "title": "Meeting Prep Follow-Up",
                            "notes": "{{prev.output}}"
                        ]
                    )
                ]
            )
        ]
    }
}
