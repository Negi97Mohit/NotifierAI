import Foundation

public enum ActivityKind: String, Codable, CaseIterable, Sendable {
    case actionExecution = "Action Execution"
    case mcpToolCall = "MCP Tool Call"
    case nativeIntegration = "Native Integration"
    case notificationProcessing = "Notification Analysis"
    case discoveryScan = "App Discovery"
    case connectionEvent = "Connection"
}

/// Auditable log entry displayed in the Activity tab and persisted via SwiftData.
public struct ActivityLogEntry: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let kind: ActivityKind
    public let title: String
    public let subtitle: String
    public let status: ExecutionOutcomeStatus
    public let detail: String
    public let appName: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        kind: ActivityKind,
        title: String,
        subtitle: String,
        status: ExecutionOutcomeStatus,
        detail: String,
        appName: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.status = status
        self.detail = detail
        self.appName = appName
    }
}
