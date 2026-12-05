import Foundation

/// Transport protocol supported by the NotifierAI MCP client.
public enum MCPTransportType: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Standard remote Streamable HTTP transport (MCP 2025-03-26+).
    case streamableHTTP = "Streamable HTTP"
    /// Built-in on-device JSON-RPC demonstration server for testing without external infra.
    case localDemo = "Built-in Demo Server"

    public var id: String { rawValue }
}

/// Authentication type for an MCP server connection.
public enum MCPAuthType: String, Codable, CaseIterable, Identifiable, Sendable {
    case none = "None"
    case bearerToken = "Bearer Token"
    case customHeader = "API Key Header"

    public var id: String { rawValue }
}

/// Configuration for a registered MCP server.
/// Sensitive credentials (tokens / API keys) are stored separately in Keychain
/// referenced by `keychainAccountKey`.
public struct MCPServerConfig: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var serverURL: String
    public var transportType: MCPTransportType
    public var authType: MCPAuthType
    public var authHeaderName: String
    public var linkedAppID: String?
    public var isAutoConnect: Bool
    public var disabledToolNames: Set<String>
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        serverURL: String,
        transportType: MCPTransportType = .streamableHTTP,
        authType: MCPAuthType = .none,
        authHeaderName: String = "X-API-Key",
        linkedAppID: String? = nil,
        isAutoConnect: Bool = false,
        disabledToolNames: Set<String> = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.serverURL = serverURL
        self.transportType = transportType
        self.authType = authType
        self.authHeaderName = authHeaderName
        self.linkedAppID = linkedAppID
        self.isAutoConnect = isAutoConnect
        self.disabledToolNames = disabledToolNames
        self.createdAt = createdAt
    }

    public var keychainAccountKey: String {
        "mcp.server.credential.\(id.uuidString)"
    }
}

/// Runtime state of a connected or disconnected MCP server.
public enum MCPConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected(protocolVersion: String, serverTitle: String)
    case failed(String)

    public var label: String {
        switch self {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting..."
        case .connected: return "Connected"
        case .failed: return "Connection Failed"
        }
    }

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

// MARK: - JSON-RPC 2.0 & MCP Protocol Primitives

/// Lightweight type-erased JSON value for arbitrary MCP tool schemas and arguments.
public enum JSONValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case integer(Int)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let boolVal = try? container.decode(Bool.self) {
            self = .bool(boolVal)
        } else if let intVal = try? container.decode(Int.self) {
            self = .integer(intVal)
        } else if let doubleVal = try? container.decode(Double.self) {
            self = .number(doubleVal)
        } else if let stringVal = try? container.decode(String.self) {
            self = .string(stringVal)
        } else if let arrayVal = try? container.decode([JSONValue].self) {
            self = .array(arrayVal)
        } else if let objectVal = try? container.decode([String: JSONValue].self) {
            self = .object(objectVal)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .number(let v): try container.encode(v)
        case .integer(let v): try container.encode(v)
        case .bool(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .null: try container.encodeNil()
        }
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let o) = self { return o }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let a) = self { return a }
        return nil
    }

    public func prettyPrinted() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}

public struct JSONRPCRequest: Codable, Sendable {
    public let jsonrpc: String
    public let id: String?
    public let method: String
    public let params: JSONValue?

    public init(id: String? = UUID().uuidString, method: String, params: JSONValue? = nil) {
        self.jsonrpc = "2.0"
        self.id = id
        self.method = method
        self.params = params
    }
}

public struct JSONRPCErrorPayload: Codable, Error, Sendable {
    public let code: Int
    public let message: String
    public let data: JSONValue?
}

public struct JSONRPCResponse: Codable, Sendable {
    public let jsonrpc: String
    public let id: String?
    public let result: JSONValue?
    public let error: JSONRPCErrorPayload?
}

public struct MCPToolAnnotations: Codable, Hashable, Sendable {
    public let title: String?
    public let readOnlyHint: Bool?
    public let destructiveHint: Bool?
    public let idempotentHint: Bool?
    public let openWorldHint: Bool?
}

/// An MCP Tool discovered from `tools/list`.
public struct MCPToolDefinition: Identifiable, Codable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let title: String?
    public let description: String?
    public let inputSchema: JSONValue
    public let annotations: MCPToolAnnotations?

    /// Extracts top-level property definitions for generating dynamic SwiftUI parameter forms.
    public var schemaProperties: [MCPSchemaProperty] {
        guard case .object(let root) = inputSchema,
              case .object(let props)? = root["properties"] else {
            return []
        }
        var requiredSet: Set<String> = []
        if case .array(let reqArr)? = root["required"] {
            for item in reqArr {
                if let str = item.stringValue { requiredSet.insert(str) }
            }
        }
        return props.keys.sorted().map { key in
            let meta = props[key]?.objectValue ?? [:]
            let typeStr = meta["type"]?.stringValue ?? "string"
            let desc = meta["description"]?.stringValue ?? ""
            var enumValues: [String] = []
            if case .array(let enums)? = meta["enum"] {
                enumValues = enums.compactMap(\.stringValue)
            }
            return MCPSchemaProperty(
                name: key,
                type: typeStr,
                description: desc,
                isRequired: requiredSet.contains(key),
                enumValues: enumValues
            )
        }
    }
}

public struct MCPSchemaProperty: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let type: String
    public let description: String
    public let isRequired: Bool
    public let enumValues: [String]
}

public struct MCPToolsListResult: Codable, Sendable {
    public let tools: [MCPToolDefinition]
    public let nextCursor: String?
}

public struct MCPContentBlock: Codable, Hashable, Sendable {
    public let type: String
    public let text: String?
    public let mimeType: String?
}

public struct MCPCallToolResult: Codable, Sendable {
    public let content: [MCPContentBlock]
    public let isError: Bool?

    public var combinedText: String {
        let parts = content.compactMap(\.text).filter { !$0.isEmpty }
        return parts.isEmpty ? "(No text output)" : parts.joined(separator: "\n")
    }
}

public struct MCPInitializeResult: Codable, Sendable {
    public struct ServerInfo: Codable, Sendable {
        public let name: String
        public let title: String?
        public let version: String
    }

    public let protocolVersion: String
    public let serverInfo: ServerInfo
    public let instructions: String?
}
