import Foundation

/// Supported mechanisms through which NotifierAI can connect to an application or service.
public enum IntegrationType: String, Codable, CaseIterable, Identifiable, Sendable {
    case mcp = "MCP Server"
    case restAPI = "REST API"
    case appIntents = "App Intents"
    case shortcuts = "Shortcuts"
    case urlScheme = "URL Scheme"
    case nativeFramework = "Native iOS Framework"
    case manual = "Manual"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .mcp: return "network"
        case .restAPI: return "arrow.left.arrow.right"
        case .appIntents: return "sparkles.rectangle.stack"
        case .shortcuts: return "square.stack.3d.up"
        case .urlScheme: return "link"
        case .nativeFramework: return "iphone"
        case .manual: return "hand.raised"
        }
    }
}

/// Connection lifecycle state for an integration or service.
public enum ConnectionStatus: String, Codable, Sendable {
    case connected = "Connected"
    case available = "Available"
    case disconnected = "Disconnected"
    case requiresPermission = "Permission Required"
    case requiresConfiguration = "Setup Required"
    case unavailable = "Unavailable"
    case error = "Error"
}

/// Authentication mechanism required by an integration.
public enum AuthRequirement: String, Codable, CaseIterable, Identifiable, Sendable {
    case none = "None"
    case bearerToken = "Bearer Token"
    case apiKeyHeader = "API Key Header"
    case oauth2 = "OAuth 2.0 (Planned)"
    case iosPermission = "iOS System Permission"

    public var id: String { rawValue }
}

/// Permission scope required before a capability or integration can run.
public enum PermissionScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case calendar = "Calendar"
    case reminders = "Reminders"
    case contacts = "Contacts"
    case notifications = "Notifications"
    case localNetwork = "Local Network"
    case keychain = "Keychain"

    public var id: String { rawValue }
}

/// Sensitivity level controlling whether the Action Engine requires explicit user confirmation.
public enum ActionSensitivity: String, Codable, Sendable {
    /// Read-only queries (listing events, checking status, inspecting schemas).
    case readOnly = "Read Only"
    /// Creates or updates local data or sends benign requests.
    case standard = "Standard"
    /// Destructive, financial, external messaging, or state-mutating operations.
    case sensitive = "Sensitive"
}

/// A discrete capability declared in an application's manifest or discovered via MCP.
public struct AppCapability: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    public let integrationType: IntegrationType
    public let actionIdentifier: String
    public let sensitivity: ActionSensitivity
    public let requiredPermissions: [PermissionScope]
    public let isVerifiedExecutable: Bool
    public let parameterHints: [String]

    public init(
        id: String,
        title: String,
        summary: String,
        integrationType: IntegrationType,
        actionIdentifier: String,
        sensitivity: ActionSensitivity = .standard,
        requiredPermissions: [PermissionScope] = [],
        isVerifiedExecutable: Bool = true,
        parameterHints: [String] = []
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.integrationType = integrationType
        self.actionIdentifier = actionIdentifier
        self.sensitivity = sensitivity
        self.requiredPermissions = requiredPermissions
        self.isVerifiedExecutable = isVerifiedExecutable
        self.parameterHints = parameterHints
    }
}

/// Supported HTTP methods for custom REST API integrations.
public enum HTTPMethodKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"

    public var id: String { rawValue }
}

/// Structured configuration for authenticated REST API integrations.
public struct RESTEndpointConfig: Codable, Hashable, Sendable {
    public var method: HTTPMethodKind
    public var headers: [String: String]
    public var bodyTemplate: String?
    public var authHeaderName: String
    public var keychainAccountID: String?

    public init(
        method: HTTPMethodKind = .get,
        headers: [String: String] = [:],
        bodyTemplate: String? = nil,
        authHeaderName: String = "Authorization",
        keychainAccountID: String? = nil
    ) {
        self.method = method
        self.headers = headers
        self.bodyTemplate = bodyTemplate
        self.authHeaderName = authHeaderName
        self.keychainAccountID = keychainAccountID
    }
}

/// A concrete integration binding attached to an application in the Integration Registry.
/// Multiple integrations can belong to a single application (e.g., URL scheme + MCP server + Shortcut).
public struct RegisteredIntegration: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let appID: String
    public let appName: String
    public var serviceName: String
    public var integrationType: IntegrationType
    public var status: ConnectionStatus
    public var authRequirement: AuthRequirement
    public var requiredPermissions: [PermissionScope]
    public var capabilities: [AppCapability]
    public var mcpServerID: UUID?
    public var urlScheme: String?
    public var endpointURL: String?
    public var shortcutName: String?
    public var restConfig: RESTEndpointConfig?
    public var lastVerifiedAt: Date?
    public var statusMessage: String?

    public init(
        id: UUID = UUID(),
        appID: String,
        appName: String,
        serviceName: String,
        integrationType: IntegrationType,
        status: ConnectionStatus,
        authRequirement: AuthRequirement = .none,
        requiredPermissions: [PermissionScope] = [],
        capabilities: [AppCapability] = [],
        mcpServerID: UUID? = nil,
        urlScheme: String? = nil,
        endpointURL: String? = nil,
        shortcutName: String? = nil,
        restConfig: RESTEndpointConfig? = nil,
        lastVerifiedAt: Date? = nil,
        statusMessage: String? = nil
    ) {
        self.id = id
        self.appID = appID
        self.appName = appName
        self.serviceName = serviceName
        self.integrationType = integrationType
        self.status = status
        self.authRequirement = authRequirement
        self.requiredPermissions = requiredPermissions
        self.capabilities = capabilities
        self.mcpServerID = mcpServerID
        self.urlScheme = urlScheme
        self.endpointURL = endpointURL
        self.shortcutName = shortcutName
        self.restConfig = restConfig
        self.lastVerifiedAt = lastVerifiedAt
        self.statusMessage = statusMessage
    }
}

/// Request submitted to the central ActionEngine.
public struct ActionRequest: Identifiable, Sendable {
    public let id: UUID
    public let appID: String
    public let appName: String
    public let capability: AppCapability
    public let parameters: [String: String]
    public let sourceDescription: String
    public let requestedAt: Date

    public init(
        id: UUID = UUID(),
        appID: String,
        appName: String,
        capability: AppCapability,
        parameters: [String: String] = [:],
        sourceDescription: String = "Manual",
        requestedAt: Date = Date()
    ) {
        self.id = id
        self.appID = appID
        self.appName = appName
        self.capability = capability
        self.parameters = parameters
        self.sourceDescription = sourceDescription
        self.requestedAt = requestedAt
    }
}

/// Key-value metadata pair displayed in rich structured response cards.
public struct ResponseKeyValue: Identifiable, Hashable, Sendable {
    public let id: String
    public let key: String
    public let value: String

    public init(key: String, value: String) {
        self.id = "\(key)::\(value)"
        self.key = key
        self.value = value
    }
}

/// Rich typed response payload rendered by `StructuredResponseView` rather than limiting outputs to plain text.
public enum ActionResponsePayload: Sendable {
    case calendarEvents([CalendarEventSummary])
    case conflictReport(CalendarConflictReport)
    case reminders([ReminderItemSummary])
    case contacts([ContactSummary])
    case structuredJSON(statusCode: Int?, endpoint: String, fields: [ResponseKeyValue], rawJSON: String)
    case mcpOutput(serverName: String, toolName: String, fields: [ResponseKeyValue], rawText: String)
    case appHandoff(appName: String, url: URL)
    case text(String)
}

/// Contextual next-step action surfaced directly inside a response card.
public struct ActionFollowUp: Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let systemImage: String
    public let appID: String
    public let appName: String
    public let capability: AppCapability
    public let parameters: [String: String]

    public init(
        id: UUID = UUID(),
        title: String,
        systemImage: String,
        appID: String,
        appName: String,
        capability: AppCapability,
        parameters: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.appID = appID
        self.appName = appName
        self.capability = capability
        self.parameters = parameters
    }
}

/// Execution outcome produced by the ActionEngine after running and verifying an action.
public struct ActionExecutionResult: Identifiable, Sendable {
    public let id: UUID
    public let requestID: UUID
    public let status: ExecutionOutcomeStatus
    public let title: String
    public let detail: String
    public let outputPayload: String?
    public let responsePayload: ActionResponsePayload?
    public let followUps: [ActionFollowUp]
    public let fallbackURL: URL?
    public let executedAt: Date

    public init(
        id: UUID = UUID(),
        requestID: UUID,
        status: ExecutionOutcomeStatus,
        title: String,
        detail: String,
        outputPayload: String? = nil,
        responsePayload: ActionResponsePayload? = nil,
        followUps: [ActionFollowUp] = [],
        fallbackURL: URL? = nil,
        executedAt: Date = Date()
    ) {
        self.id = id
        self.requestID = requestID
        self.status = status
        self.title = title
        self.detail = detail
        self.outputPayload = outputPayload
        self.responsePayload = responsePayload
        self.followUps = followUps
        self.fallbackURL = fallbackURL
        self.executedAt = executedAt
    }
}

public enum ExecutionOutcomeStatus: String, Codable, Sendable {
    case succeeded = "Succeeded"
    case failed = "Failed"
    case unsupported = "Unsupported"
    case permissionDenied = "Permission Required"
    case cancelled = "Cancelled"
}
