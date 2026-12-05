import Foundation
import Observation

/// Manages MCP server registrations, Keychain credentials, protocol handshakes,
/// tool discovery (`tools/list`), tool enable/disable toggles, and tool execution (`tools/call`).
@MainActor
@Observable
public final class MCPClientService {
    public private(set) var servers: [MCPServerConfig] = []
    public private(set) var connectionStates: [UUID: MCPConnectionState] = [:]
    public private(set) var discoveredTools: [UUID: [MCPToolDefinition]] = [:]
    public private(set) var serverInstructions: [UUID: String] = [:]

    private var activeTransports: [UUID: MCPTransport] = [:]
    private var sessionIDs: [UUID: String] = [:]

    private let store: LocalStore
    private let keychain: KeychainStore
    private let decoder = JSONDecoder()

    public init(store: LocalStore, keychain: KeychainStore = .shared, seedDemoIfEmpty: Bool = false) {
        self.store = store
        self.keychain = keychain
        loadServers(seedDemoIfEmpty: seedDemoIfEmpty)
    }

    private func loadServers(seedDemoIfEmpty: Bool) {
        var existing = store.loadMCPServers()
        if existing.isEmpty && seedDemoIfEmpty {
            let demo = MCPServerConfig(
                name: "NotifierAI Test MCP Server",
                serverURL: "local://test.notifierai.mcp",
                transportType: .localDemo,
                authType: .none,
                linkedAppID: nil,
                isAutoConnect: true
            )
            store.saveMCPServer(demo)
            existing = [demo]
        }
        self.servers = existing
        for server in existing {
            connectionStates[server.id] = .disconnected
        }
    }

    /// Connects any servers marked `isAutoConnect` (such as the local demo server on first launch).
    public func connectAutoStartServers() async {
        for server in servers where server.isAutoConnect {
            if !(connectionStates[server.id]?.isConnected ?? false) {
                try? await connect(serverID: server.id)
            }
        }
    }

    @discardableResult
    public func addServer(
        name: String,
        serverURL: String,
        transportType: MCPTransportType,
        authType: MCPAuthType,
        authHeaderName: String,
        secretCredential: String?,
        linkedAppID: String?,
        isAutoConnect: Bool
    ) throws -> MCPServerConfig {
        let config = MCPServerConfig(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            serverURL: serverURL.trimmingCharacters(in: .whitespacesAndNewlines),
            transportType: transportType,
            authType: authType,
            authHeaderName: authHeaderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "X-API-Key" : authHeaderName,
            linkedAppID: linkedAppID,
            isAutoConnect: isAutoConnect
        )

        if let secret = secretCredential?.trimmingCharacters(in: .whitespacesAndNewlines), !secret.isEmpty {
            try keychain.save(secret, for: config.keychainAccountKey)
        }

        store.saveMCPServer(config)
        servers.append(config)
        connectionStates[config.id] = .disconnected
        return config
    }

    public func updateCredential(_ secret: String, for serverID: UUID) throws {
        guard let server = servers.first(where: { $0.id == serverID }) else { return }
        if secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try keychain.delete(account: server.keychainAccountKey)
        } else {
            try keychain.save(secret, for: server.keychainAccountKey)
        }
    }

    public func hasStoredCredential(for serverID: UUID) -> Bool {
        guard let server = servers.first(where: { $0.id == serverID }) else { return false }
        return keychain.hasValue(account: server.keychainAccountKey)
    }

    public func deleteServer(id: UUID) async {
        await disconnect(serverID: id)
        if let server = servers.first(where: { $0.id == id }) {
            try? keychain.delete(account: server.keychainAccountKey)
        }
        store.deleteMCPServer(id: id)
        servers.removeAll { $0.id == id }
        connectionStates[id] = nil
        discoveredTools[id] = nil
        serverInstructions[id] = nil
    }

    /// Performs MCP `initialize`, `notifications/initialized`, and initial `tools/list`.
    public func connect(serverID: UUID) async throws {
        guard let server = servers.first(where: { $0.id == serverID }) else {
            throw MCPClientError.notConnected
        }

        connectionStates[serverID] = .connecting
        do {
            let transport = try makeTransport(for: server)
            let authHeader = resolveAuthHeader(for: server)

            let initParams: JSONValue = .object([
                "protocolVersion": .string("2025-03-26"),
                "capabilities": .object([
                    "roots": .object(["listChanged": .bool(false)])
                ]),
                "clientInfo": .object([
                    "name": .string("NotifierAI"),
                    "version": .string("1.0.0")
                ])
            ])

            let initReq = JSONRPCRequest(method: "initialize", params: initParams)
            let initResp = try await transport.send(request: initReq, sessionID: nil, authHeader: authHeader)

            guard let resultValue = initResp.rpcResponse?.result else {
                throw MCPClientError.invalidResponse("Server returned empty initialize result.")
            }

            let initData = try JSONEncoder().encode(resultValue)
            let initResult = try decoder.decode(MCPInitializeResult.self, from: initData)

            if let sid = initResp.sessionID {
                sessionIDs[serverID] = sid
            }

            // Send mandatory notifications/initialized
            let initializedNotification = JSONRPCRequest(id: nil, method: "notifications/initialized", params: nil)
            _ = try await transport.send(
                request: initializedNotification,
                sessionID: sessionIDs[serverID],
                authHeader: authHeader
            )

            activeTransports[serverID] = transport
            serverInstructions[serverID] = initResult.instructions
            connectionStates[serverID] = .connected(
                protocolVersion: initResult.protocolVersion,
                serverTitle: initResult.serverInfo.title ?? initResult.serverInfo.name
            )

            try await refreshTools(serverID: serverID)
        } catch {
            connectionStates[serverID] = .failed(error.localizedDescription)
            throw error
        }
    }

    public func disconnect(serverID: UUID) async {
        if let transport = activeTransports[serverID],
           let server = servers.first(where: { $0.id == serverID }) {
            await transport.closeSession(
                sessionID: sessionIDs[serverID],
                authHeader: resolveAuthHeader(for: server)
            )
        }
        activeTransports[serverID] = nil
        sessionIDs[serverID] = nil
        connectionStates[serverID] = .disconnected
    }

    public func refreshTools(serverID: UUID) async throws {
        guard let server = servers.first(where: { $0.id == serverID }),
              let transport = activeTransports[serverID] else {
            throw MCPClientError.notConnected
        }

        let authHeader = resolveAuthHeader(for: server)
        var accumulated: [MCPToolDefinition] = []
        var cursor: String? = nil

        repeat {
            let params: JSONValue? = cursor.map { .object(["cursor": .string($0)]) }
            let req = JSONRPCRequest(method: "tools/list", params: params)
            let resp = try await transport.send(
                request: req,
                sessionID: sessionIDs[serverID],
                authHeader: authHeader
            )

            guard let resultValue = resp.rpcResponse?.result else {
                throw MCPClientError.invalidResponse("Empty tools/list response.")
            }
            let data = try JSONEncoder().encode(resultValue)
            let page = try decoder.decode(MCPToolsListResult.self, from: data)
            accumulated.append(contentsOf: page.tools)
            cursor = page.nextCursor
        } while cursor != nil

        discoveredTools[serverID] = accumulated
    }

    public func setToolEnabled(_ enabled: Bool, toolName: String, serverID: UUID) {
        guard let idx = servers.firstIndex(where: { $0.id == serverID }) else { return }
        if enabled {
            servers[idx].disabledToolNames.remove(toolName)
        } else {
            servers[idx].disabledToolNames.insert(toolName)
        }
        store.saveMCPServer(servers[idx])
    }

    public func isToolEnabled(_ toolName: String, serverID: UUID) -> Bool {
        guard let server = servers.first(where: { $0.id == serverID }) else { return false }
        return !server.disabledToolNames.contains(toolName)
    }

    public func callTool(
        serverID: UUID,
        toolName: String,
        arguments: [String: JSONValue]
    ) async throws -> MCPCallToolResult {
        guard let server = servers.first(where: { $0.id == serverID }),
              let transport = activeTransports[serverID],
              connectionStates[serverID]?.isConnected == true else {
            throw MCPClientError.notConnected
        }
        guard isToolEnabled(toolName, serverID: serverID) else {
            throw MCPClientError.toolDisabled(toolName)
        }

        let params: JSONValue = .object([
            "name": .string(toolName),
            "arguments": .object(arguments)
        ])
        let req = JSONRPCRequest(method: "tools/call", params: params)
        let resp = try await transport.send(
            request: req,
            sessionID: sessionIDs[serverID],
            authHeader: resolveAuthHeader(for: server)
        )

        guard let resultValue = resp.rpcResponse?.result else {
            throw MCPClientError.invalidResponse("Empty tools/call response.")
        }
        let data = try JSONEncoder().encode(resultValue)
        return try decoder.decode(MCPCallToolResult.self, from: data)
    }

    public func enabledToolsCount(for serverID: UUID) -> Int {
        guard let tools = discoveredTools[serverID],
              let server = servers.first(where: { $0.id == serverID }) else {
            return 0
        }
        return tools.filter { !server.disabledToolNames.contains($0.name) }.count
    }

    // MARK: - Helpers

    private func makeTransport(for server: MCPServerConfig) throws -> MCPTransport {
        switch server.transportType {
        case .localDemo:
            return LocalDemoMCPTransport()
        case .streamableHTTP:
            guard let url = URL(string: server.serverURL),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else {
                throw MCPClientError.invalidServerURL(server.serverURL)
            }
            return StreamableHTTPTransport(endpointURL: url)
        }
    }

    private func resolveAuthHeader(for server: MCPServerConfig) -> (name: String, value: String)? {
        guard server.authType != .none,
              let secret = keychain.read(account: server.keychainAccountKey),
              !secret.isEmpty else {
            return nil
        }

        switch server.authType {
        case .none:
            return nil
        case .bearerToken:
            return ("Authorization", "Bearer \(secret)")
        case .customHeader:
            return (server.authHeaderName, secret)
        }
    }
}
