import Foundation

/// A single step inside a multi-step contextual workflow.
public struct WorkflowStepDefinition: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var subtitle: String
    public var appID: String
    public var appName: String
    public var capability: AppCapability
    public var parameters: [String: String]
    public var isEnabled: Bool
    /// When true, a failure in this step pauses/stops downstream dependent steps.
    public var stopOnFailure: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String,
        appID: String,
        appName: String,
        capability: AppCapability,
        parameters: [String: String] = [:],
        isEnabled: Bool = true,
        stopOnFailure: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.appID = appID
        self.appName = appName
        self.capability = capability
        self.parameters = parameters
        self.isEnabled = isEnabled
        self.stopOnFailure = stopOnFailure
    }
}

/// Reusable or notification-generated multi-step task plan.
public struct WorkflowPlan: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var summary: String
    public var category: AppCategory
    public var iconSymbol: String
    public var steps: [WorkflowStepDefinition]
    public var isCustomSaved: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        category: AppCategory = .productivity,
        iconSymbol: String = "arrow.triangle.branch",
        steps: [WorkflowStepDefinition],
        isCustomSaved: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.category = category
        self.iconSymbol = iconSymbol
        self.steps = steps
        self.isCustomSaved = isCustomSaved
        self.createdAt = createdAt
    }
}

public enum WorkflowStepRunStatus: String, Sendable {
    case pending = "Pending"
    case running = "Running"
    case awaitingApproval = "Awaiting Approval"
    case succeeded = "Completed"
    case failed = "Failed"
    case skipped = "Skipped"
}

public struct WorkflowStepExecutionState: Identifiable, Sendable {
    public let id: UUID
    public let step: WorkflowStepDefinition
    public var status: WorkflowStepRunStatus
    public var result: ActionExecutionResult?

    public init(
        step: WorkflowStepDefinition,
        status: WorkflowStepRunStatus = .pending,
        result: ActionExecutionResult? = nil
    ) {
        self.id = step.id
        self.step = step
        self.status = status
        self.result = result
    }
}
