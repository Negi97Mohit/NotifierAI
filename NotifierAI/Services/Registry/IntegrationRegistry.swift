import Foundation
import Observation

/// Unified Integration Registry mapping each application to one or more concrete integrations
/// (Native Frameworks, MCP Servers, REST APIs, App Intents, Shortcuts, URL Schemes, Manual).
///
/// An installed application is NEVER assumed to have an MCP server automatically.
/// Multiple integrations can be attached to the same application.
@MainActor
@Observable
public final class IntegrationRegistry {
    public private(set) var integrations: [RegisteredIntegration] = []

    private let discoveryService: AppDiscoveryService
    private let mcpClient: MCPClientService
    private let permissionManager: PermissionManager
    private let store: LocalStore
    private let keychain: KeychainStore

    public init(
        discoveryService: AppDiscoveryService,
        mcpClient: MCPClientService,
        permissionManager: PermissionManager,
        store: LocalStore,
        keychain: KeychainStore = .shared
    ) {
        self.discoveryService = discoveryService
        self.mcpClient = mcpClient
        self.permissionManager = permissionManager
        self.store = store
        self.keychain = keychain
        rebuildRegistry()
    }

    /// Recomputes live integration entries from:
    /// 1. Discovered apps & manifests (Native frameworks + URL schemes + Shortcuts)
    /// 2. Connected/configured MCP servers & their enabled tools
    /// 3. User-added custom REST API / Shortcut / Manual integrations
    public func rebuildRegistry() {
        var result: [RegisteredIntegration] = []

        for app in discoveryService.apps {
            // Native Framework capabilities
            let nativeCaps = app.capabilities.filter { $0.integrationType == .nativeFramework }
            if !nativeCaps.isEmpty {
                let permsGranted = permissionManager.areAllGranted(app.requiredPermissions)
                result.append(RegisteredIntegration(
                    appID: app.id,
                    appName: app.name,
                    serviceName: "\(app.name) (EventKit / Contacts)",
                    integrationType: .nativeFramework,
                    status: permsGranted ? .connected : .requiresPermission,
                    authRequirement: .iosPermission,
                    requiredPermissions: app.requiredPermissions,
                    capabilities: nativeCaps,
                    lastVerifiedAt: permsGranted ? Date() : nil,
                    statusMessage: permsGranted
                        ? "System permission granted."
                        : "Grant \(app.requiredPermissions.map(\.rawValue).joined(separator: ", ")) permission when ready."
                ))
            }

            // URL Scheme integration
            let urlCaps = app.capabilities.filter { $0.integrationType == .urlScheme }
            if let scheme = app.urlScheme, !urlCaps.isEmpty {
                let status: ConnectionStatus
                let message: String
                if app.isInstalledOnDevice == true {
                    status = .available
                    message = "Detected via \(scheme) URL scheme."
                } else if app.isInstalledOnDevice == false {
                    status = .unavailable
                    message = "Scheme \(scheme) is not installed on this device."
                } else {
                    status = .requiresConfiguration
                    message = "Custom scheme not in LSApplicationQueriesSchemes; launch attempted on demand."
                }
                result.append(RegisteredIntegration(
                    appID: app.id,
                    appName: app.name,
                    serviceName: "\(app.name) URL Launcher",
                    integrationType: .urlScheme,
                    status: status,
                    authRequirement: .none,
                    capabilities: urlCaps,
                    urlScheme: scheme,
                    statusMessage: message
                ))
            }

            // Shortcuts integration
            let shortcutCaps = app.capabilities.filter { $0.integrationType == .shortcuts }
            if !shortcutCaps.isEmpty {
                result.append(RegisteredIntegration(
                    appID: app.id,
                    appName: app.name,
                    serviceName: "\(app.name) Shortcuts Bridge",
                    integrationType: .shortcuts,
                    status: .available,
                    authRequirement: .none,
                    capabilities: shortcutCaps,
                    statusMessage: "Executes user-created Apple Shortcuts via shortcuts://."
                ))
            }
        }

        // MCP Server Integrations (explicitly configured; never inferred from app install state)
        for server in mcpClient.servers {
            let state = mcpClient.connectionStates[server.id] ?? .disconnected
            let tools = mcpClient.discoveredTools[server.id] ?? []
            let enabledTools = tools.filter { !server.disabledToolNames.contains($0.name) }

            let targetAppID = server.linkedAppID ?? "notifierai.demo_mcp_hub"
            let targetAppName = discoveryService.app(withID: targetAppID)?.name ?? server.name

            let capabilities = enabledTools.map { tool in
                let isDestructive = tool.annotations?.destructiveHint ?? false
                let isReadOnly = tool.annotations?.readOnlyHint ?? false
                let sensitivity: ActionSensitivity = isDestructive ? .sensitive : (isReadOnly ? .readOnly : .standard)
                return AppCapability(
                    id: "mcp.\(server.id.uuidString).\(tool.name)",
                    title: tool.title ?? tool.name,
                    summary: tool.description ?? "MCP tool exposed by \(server.name).",
                    integrationType: .mcp,
                    actionIdentifier: "mcp.tool.\(server.id.uuidString).\(tool.name)",
                    sensitivity: sensitivity,
                    requiredPermissions: [],
                    isVerifiedExecutable: state.isConnected,
                    parameterHints: tool.schemaProperties.map(\.name)
                )
            }

            let status: ConnectionStatus
            switch state {
            case .connected: status = .connected
            case .connecting: status = .available
            case .disconnected: status = .disconnected
            case .failed: status = .error
            }

            result.append(RegisteredIntegration(
                appID: targetAppID,
                appName: targetAppName,
                serviceName: server.name,
                integrationType: .mcp,
                status: status,
                authRequirement: server.authType == .none ? .none : (server.authType == .bearerToken ? .bearerToken : .apiKeyHeader),
                capabilities: capabilities,
                mcpServerID: server.id,
                endpointURL: server.serverURL,
                lastVerifiedAt: state.isConnected ? Date() : nil,
                statusMessage: "\(state.label) • \(enabledTools.count) active tool(s)"
            ))
        }

        // Custom persisted integrations (REST endpoints, named Shortcuts, manual links)
        result.append(contentsOf: store.loadCustomIntegrations())
        self.integrations = result
    }

    public func integrations(forAppID appID: String) -> [RegisteredIntegration] {
        integrations.filter { $0.appID == appID }
    }

    public func connectedIntegrations() -> [RegisteredIntegration] {
        integrations.filter { $0.status == .connected }
    }

    public func allExecutableCapabilities() -> [(appID: String, appName: String, capability: AppCapability)] {
        integrations.flatMap { integration in
            integration.capabilities
                .filter(\.isVerifiedExecutable)
                .map { (integration.appID, integration.appName, $0) }
        }
    }

    public func customIntegration(id: UUID) -> RegisteredIntegration? {
        integrations.first { $0.id == id }
    }

    public func addCustomIntegration(
        appID: String,
        appName: String,
        serviceName: String,
        integrationType: IntegrationType,
        endpointURL: String? = nil,
        shortcutName: String? = nil,
        capabilityTitle: String,
        capabilitySummary: String,
        restConfig: RESTEndpointConfig? = nil,
        authRequirement: AuthRequirement? = nil,
        authSecret: String? = nil
    ) {
        let integrationID = UUID()
        var effectiveRESTConfig = restConfig
        let effectiveAuth = authRequirement ?? (integrationType == .restAPI ? .none : .none)

        if integrationType == .restAPI {
            var cfg = restConfig ?? RESTEndpointConfig()
            if effectiveAuth != .none, let secret = authSecret?.trimmingCharacters(in: .whitespacesAndNewlines), !secret.isEmpty {
                let accountID = "rest.\(integrationID.uuidString)"
                try? keychain.save(secret, for: accountID)
                cfg.keychainAccountID = accountID
            }
            effectiveRESTConfig = cfg
        }

        let extractedHints = Self.extractTemplateParameters(from: [
            endpointURL,
            effectiveRESTConfig?.bodyTemplate
        ])

        let actionIdentifier: String
        let parameterHints: [String]
        let sensitivity: ActionSensitivity

        switch integrationType {
        case .shortcuts:
            actionIdentifier = "shortcuts.run"
            parameterHints = shortcutName?.isEmpty == false ? ["input"] : ["name", "input"]
            sensitivity = .standard
        case .restAPI:
            actionIdentifier = "rest.request.\(integrationID.uuidString)"
            parameterHints = extractedHints
            sensitivity = (effectiveRESTConfig?.method ?? .get) == .get ? .readOnly : .standard
        case .urlScheme:
            actionIdentifier = "url.template"
            parameterHints = extractedHints
            sensitivity = .readOnly
        default:
            actionIdentifier = "url.open"
            parameterHints = []
            sensitivity = .standard
        }

        let capability = AppCapability(
            id: "custom.\(integrationID.uuidString.prefix(8).lowercased())",
            title: capabilityTitle,
            summary: capabilitySummary,
            integrationType: integrationType,
            actionIdentifier: actionIdentifier,
            sensitivity: sensitivity,
            isVerifiedExecutable: integrationType != .manual,
            parameterHints: parameterHints
        )

        let entry = RegisteredIntegration(
            id: integrationID,
            appID: appID,
            appName: appName,
            serviceName: serviceName,
            integrationType: integrationType,
            status: integrationType == .manual ? .requiresConfiguration : .available,
            authRequirement: effectiveAuth,
            capabilities: [capability],
            urlScheme: endpointURL,
            endpointURL: endpointURL,
            shortcutName: shortcutName,
            restConfig: effectiveRESTConfig,
            statusMessage: integrationType == .restAPI
                ? "\(effectiveRESTConfig?.method.rawValue ?? "GET") REST endpoint (\(effectiveAuth.rawValue))."
                : "User-configured integration."
        )
        store.saveCustomIntegration(entry)
        rebuildRegistry()
    }

    public func removeCustomIntegration(id: UUID) {
        if let existing = customIntegration(id: id), let account = existing.restConfig?.keychainAccountID {
            try? keychain.delete(account: account)
        }
        store.deleteCustomIntegration(id: id)
        rebuildRegistry()
    }

    private static func extractTemplateParameters(from strings: [String?]) -> [String] {
        var params: [String] = []
        let pattern = #"\{\{([A-Za-z0-9_.-]+)\}\}"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return params }
        for raw in strings.compactMap({ $0 }) {
            let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
            for match in regex.matches(in: raw, range: range) {
                if let nameRange = Range(match.range(at: 1), in: raw) {
                    let name = String(raw[nameRange])
                    if !params.contains(name) {
                        params.append(name)
                    }
                }
            }
        }
        return params
    }
}
