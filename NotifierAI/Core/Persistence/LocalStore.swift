import Foundation
import SwiftData

/// Central SwiftData persistence store for user-registered apps, MCP servers,
/// custom integrations, ingested notifications, and activity history.
@MainActor
public final class LocalStore {
    public let container: ModelContainer
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(inMemory: Bool = false) {
        let schema = Schema([
            StoredAppProfile.self,
            StoredMCPServer.self,
            StoredNotification.self,
            StoredActivityEntry.self,
            StoredIntegration.self,
            StoredWorkflow.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            self.container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
    }

    private var context: ModelContext { container.mainContext }

    // MARK: - Custom Apps

    public func loadCustomApps() -> [AppProfile] {
        let descriptor = FetchDescriptor<StoredAppProfile>(sortBy: [SortDescriptor(\.name)])
        guard let records = try? context.fetch(descriptor) else { return [] }
        return records.compactMap { try? decoder.decode(AppProfile.self, from: $0.payloadData) }
    }

    public func saveCustomApp(_ profile: AppProfile) {
        guard let data = try? encoder.encode(profile) else { return }
        let appID = profile.id
        let descriptor = FetchDescriptor<StoredAppProfile>(
            predicate: #Predicate { $0.appID == appID }
        )
        if let existing = try? context.fetch(descriptor).first {
            existing.name = profile.name
            existing.categoryRaw = profile.category.rawValue
            existing.updatedAt = Date()
            existing.payloadData = data
        } else {
            context.insert(StoredAppProfile(
                appID: profile.id,
                name: profile.name,
                categoryRaw: profile.category.rawValue,
                payloadData: data
            ))
        }
        try? context.save()
    }

    public func deleteCustomApp(id: String) {
        let descriptor = FetchDescriptor<StoredAppProfile>(
            predicate: #Predicate { $0.appID == id }
        )
        if let existing = try? context.fetch(descriptor).first {
            context.delete(existing)
            try? context.save()
        }
    }

    // MARK: - MCP Servers

    public func loadMCPServers() -> [MCPServerConfig] {
        let descriptor = FetchDescriptor<StoredMCPServer>(sortBy: [SortDescriptor(\.createdAt)])
        guard let records = try? context.fetch(descriptor) else { return [] }
        return records.compactMap { try? decoder.decode(MCPServerConfig.self, from: $0.payloadData) }
    }

    public func saveMCPServer(_ config: MCPServerConfig) {
        guard let data = try? encoder.encode(config) else { return }
        let serverID = config.id
        let descriptor = FetchDescriptor<StoredMCPServer>(
            predicate: #Predicate { $0.serverID == serverID }
        )
        if let existing = try? context.fetch(descriptor).first {
            existing.name = config.name
            existing.serverURL = config.serverURL
            existing.payloadData = data
        } else {
            context.insert(StoredMCPServer(
                serverID: config.id,
                name: config.name,
                serverURL: config.serverURL,
                createdAt: config.createdAt,
                payloadData: data
            ))
        }
        try? context.save()
    }

    public func deleteMCPServer(id: UUID) {
        let descriptor = FetchDescriptor<StoredMCPServer>(
            predicate: #Predicate { $0.serverID == id }
        )
        if let existing = try? context.fetch(descriptor).first {
            context.delete(existing)
            try? context.save()
        }
    }

    // MARK: - Custom Integrations

    public func loadCustomIntegrations() -> [RegisteredIntegration] {
        let descriptor = FetchDescriptor<StoredIntegration>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        guard let records = try? context.fetch(descriptor) else { return [] }
        return records.compactMap { try? decoder.decode(RegisteredIntegration.self, from: $0.payloadData) }
    }

    public func saveCustomIntegration(_ integration: RegisteredIntegration) {
        guard let data = try? encoder.encode(integration) else { return }
        let integrationID = integration.id
        let descriptor = FetchDescriptor<StoredIntegration>(
            predicate: #Predicate { $0.integrationID == integrationID }
        )
        if let existing = try? context.fetch(descriptor).first {
            existing.appID = integration.appID
            existing.serviceName = integration.serviceName
            existing.updatedAt = Date()
            existing.payloadData = data
        } else {
            context.insert(StoredIntegration(
                integrationID: integration.id,
                appID: integration.appID,
                serviceName: integration.serviceName,
                payloadData: data
            ))
        }
        try? context.save()
    }

    public func deleteCustomIntegration(id: UUID) {
        let descriptor = FetchDescriptor<StoredIntegration>(
            predicate: #Predicate { $0.integrationID == id }
        )
        if let existing = try? context.fetch(descriptor).first {
            context.delete(existing)
            try? context.save()
        }
    }

    // MARK: - Notifications

    public func loadNotifications() -> [IngestedNotification] {
        let descriptor = FetchDescriptor<StoredNotification>(
            sortBy: [SortDescriptor(\.receivedAt, order: .reverse)]
        )
        guard let records = try? context.fetch(descriptor) else { return [] }
        return records.compactMap { try? decoder.decode(IngestedNotification.self, from: $0.payloadData) }
    }

    public func saveNotification(_ notification: IngestedNotification) {
        guard let data = try? encoder.encode(notification) else { return }
        let notificationID = notification.id
        let descriptor = FetchDescriptor<StoredNotification>(
            predicate: #Predicate { $0.notificationID == notificationID }
        )
        if let existing = try? context.fetch(descriptor).first {
            existing.payloadData = data
        } else {
            context.insert(StoredNotification(
                notificationID: notification.id,
                sourceAppName: notification.sourceAppName,
                title: notification.title,
                receivedAt: notification.receivedAt,
                payloadData: data
            ))
        }
        try? context.save()
    }

    public func clearNotifications() {
        let descriptor = FetchDescriptor<StoredNotification>()
        if let records = try? context.fetch(descriptor) {
            records.forEach { context.delete($0) }
            try? context.save()
        }
    }

    // MARK: - Activity History

    public func loadActivityEntries() -> [ActivityLogEntry] {
        let descriptor = FetchDescriptor<StoredActivityEntry>(
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        guard let records = try? context.fetch(descriptor) else { return [] }
        return records.compactMap { try? decoder.decode(ActivityLogEntry.self, from: $0.payloadData) }
    }

    public func saveActivityEntry(_ entry: ActivityLogEntry) {
        guard let data = try? encoder.encode(entry) else { return }
        context.insert(StoredActivityEntry(
            entryID: entry.id,
            timestamp: entry.timestamp,
            kindRaw: entry.kind.rawValue,
            statusRaw: entry.status.rawValue,
            payloadData: data
        ))
        try? context.save()
    }

    public func clearActivityEntries() {
        let descriptor = FetchDescriptor<StoredActivityEntry>()
        if let records = try? context.fetch(descriptor) {
            records.forEach { context.delete($0) }
            try? context.save()
        }
    }

    // MARK: - Workflows

    public func loadWorkflows() -> [WorkflowPlan] {
        let descriptor = FetchDescriptor<StoredWorkflow>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        guard let records = try? context.fetch(descriptor) else { return [] }
        return records.compactMap { try? decoder.decode(WorkflowPlan.self, from: $0.payloadData) }
    }

    public func saveWorkflow(_ workflow: WorkflowPlan) {
        guard let data = try? encoder.encode(workflow) else { return }
        let workflowID = workflow.id
        let descriptor = FetchDescriptor<StoredWorkflow>(
            predicate: #Predicate { $0.workflowID == workflowID }
        )
        if let existing = try? context.fetch(descriptor).first {
            existing.title = workflow.title
            existing.updatedAt = Date()
            existing.payloadData = data
        } else {
            context.insert(StoredWorkflow(
                workflowID: workflow.id,
                title: workflow.title,
                payloadData: data
            ))
        }
        try? context.save()
    }

    public func deleteWorkflow(id: UUID) {
        let descriptor = FetchDescriptor<StoredWorkflow>(
            predicate: #Predicate { $0.workflowID == id }
        )
        if let existing = try? context.fetch(descriptor).first {
            context.delete(existing)
            try? context.save()
        }
    }

    public func clearAllUserData() {
        clearNotifications()
        clearActivityEntries()
        if let apps = try? context.fetch(FetchDescriptor<StoredAppProfile>()) {
            apps.forEach { context.delete($0) }
        }
        if let integrations = try? context.fetch(FetchDescriptor<StoredIntegration>()) {
            integrations.forEach { context.delete($0) }
        }
        if let servers = try? context.fetch(FetchDescriptor<StoredMCPServer>()) {
            servers.forEach { context.delete($0) }
        }
        if let workflows = try? context.fetch(FetchDescriptor<StoredWorkflow>()) {
            workflows.forEach { context.delete($0) }
        }
        try? context.save()
    }
}
