import Foundation
import SwiftData

/// Persisted user-registered application profile (stored as encoded AppProfile JSON for forward-compatible schema evolution).
@Model
public final class StoredAppProfile {
    @Attribute(.unique) public var appID: String
    public var name: String
    public var categoryRaw: String
    public var updatedAt: Date
    public var payloadData: Data

    public init(appID: String, name: String, categoryRaw: String, updatedAt: Date = Date(), payloadData: Data) {
        self.appID = appID
        self.name = name
        self.categoryRaw = categoryRaw
        self.updatedAt = updatedAt
        self.payloadData = payloadData
    }
}

/// Persisted MCP server configuration (credentials remain in Keychain, never in SwiftData).
@Model
public final class StoredMCPServer {
    @Attribute(.unique) public var serverID: UUID
    public var name: String
    public var serverURL: String
    public var createdAt: Date
    public var payloadData: Data

    public init(serverID: UUID, name: String, serverURL: String, createdAt: Date = Date(), payloadData: Data) {
        self.serverID = serverID
        self.name = name
        self.serverURL = serverURL
        self.createdAt = createdAt
        self.payloadData = payloadData
    }
}

/// Persisted ingested notification and its local/AI analysis output.
@Model
public final class StoredNotification {
    @Attribute(.unique) public var notificationID: UUID
    public var sourceAppName: String
    public var title: String
    public var receivedAt: Date
    public var payloadData: Data

    public init(notificationID: UUID, sourceAppName: String, title: String, receivedAt: Date, payloadData: Data) {
        self.notificationID = notificationID
        self.sourceAppName = sourceAppName
        self.title = title
        self.receivedAt = receivedAt
        self.payloadData = payloadData
    }
}

/// Persisted action, MCP call, native integration, and discovery history entry.
@Model
public final class StoredActivityEntry {
    @Attribute(.unique) public var entryID: UUID
    public var timestamp: Date
    public var kindRaw: String
    public var statusRaw: String
    public var payloadData: Data

    public init(entryID: UUID, timestamp: Date, kindRaw: String, statusRaw: String, payloadData: Data) {
        self.entryID = entryID
        self.timestamp = timestamp
        self.kindRaw = kindRaw
        self.statusRaw = statusRaw
        self.payloadData = payloadData
    }
}

/// Persisted custom integration binding added by the user to an application.
@Model
public final class StoredIntegration {
    @Attribute(.unique) public var integrationID: UUID
    public var appID: String
    public var serviceName: String
    public var updatedAt: Date
    public var payloadData: Data

    public init(integrationID: UUID, appID: String, serviceName: String, updatedAt: Date = Date(), payloadData: Data) {
        self.integrationID = integrationID
        self.appID = appID
        self.serviceName = serviceName
        self.updatedAt = updatedAt
        self.payloadData = payloadData
    }
}

/// Persisted user-created or saved multi-step workflow plan.
@Model
public final class StoredWorkflow {
    @Attribute(.unique) public var workflowID: UUID
    public var title: String
    public var updatedAt: Date
    public var payloadData: Data

    public init(workflowID: UUID, title: String, updatedAt: Date = Date(), payloadData: Data) {
        self.workflowID = workflowID
        self.title = title
        self.updatedAt = updatedAt
        self.payloadData = payloadData
    }
}
