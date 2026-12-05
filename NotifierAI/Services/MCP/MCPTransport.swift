import Foundation

public enum MCPClientError: LocalizedError, Sendable {
    case invalidServerURL(String)
    case httpError(statusCode: Int, message: String)
    case sessionExpired
    case invalidResponse(String)
    case rpcError(code: Int, message: String)
    case notConnected
    case toolDisabled(String)

    public var errorDescription: String? {
        switch self {
        case .invalidServerURL(let url):
            return "Invalid MCP server URL: \(url)"
        case .httpError(let code, let message):
            return "MCP HTTP \(code): \(message)"
        case .sessionExpired:
            return "MCP session expired on server. Reconnect to establish a new session."
        case .invalidResponse(let reason):
            return "Invalid MCP response: \(reason)"
        case .rpcError(let code, let message):
            return "MCP JSON-RPC error (\(code)): \(message)"
        case .notConnected:
            return "MCP server is not connected."
        case .toolDisabled(let tool):
            return "MCP tool '\(tool)' is currently disabled."
        }
    }
}

public struct MCPTransportResponse: Sendable {
    public let rpcResponse: JSONRPCResponse?
    public let sessionID: String?
}

/// Protocol abstracting MCP message transport so remote HTTP servers and
/// the built-in local demo server share the exact same JSON-RPC lifecycle.
public protocol MCPTransport: Sendable {
    func send(
        request: JSONRPCRequest,
        sessionID: String?,
        authHeader: (name: String, value: String)?
    ) async throws -> MCPTransportResponse

    func closeSession(
        sessionID: String?,
        authHeader: (name: String, value: String)?
    ) async
}

/// Standards-compliant MCP Streamable HTTP transport (`2025-03-26` / `2025-06-18`).
/// Supports JSON responses, SSE (`text/event-stream`) single-request streams,
/// `Mcp-Session-Id` lifecycle, `MCP-Protocol-Version`, and bearer/API-key auth.
public final class StreamableHTTPTransport: MCPTransport, @unchecked Sendable {
    private let endpointURL: URL
    private let urlSession: URLSession
    private let protocolVersion = "2025-03-26"

    public init(endpointURL: URL, urlSession: URLSession = .shared) {
        self.endpointURL = endpointURL
        self.urlSession = urlSession
    }

    public func send(
        request: JSONRPCRequest,
        sessionID: String?,
        authHeader: (name: String, value: String)?
    ) async throws -> MCPTransportResponse {
        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 25
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        urlRequest.setValue(protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")

        if let sessionID, !sessionID.isEmpty {
            urlRequest.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id")
        }
        if let authHeader, !authHeader.value.isEmpty {
            urlRequest.setValue(authHeader.value, forHTTPHeaderField: authHeader.name)
        }

        let encoder = JSONEncoder()
        urlRequest.httpBody = try encoder.encode(request)

        let (data, response) = try await urlSession.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw MCPClientError.invalidResponse("Non-HTTP response received.")
        }

        let returnedSessionID = http.value(forHTTPHeaderField: "Mcp-Session-Id") ?? sessionID

        if http.statusCode == 404 && sessionID != nil {
            throw MCPClientError.sessionExpired
        }
        if http.statusCode == 202 || (http.statusCode == 200 && data.isEmpty && request.id == nil) {
            return MCPTransportResponse(rpcResponse: nil, sessionID: returnedSessionID)
        }
        guard (200..<300).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw MCPClientError.httpError(statusCode: http.statusCode, message: bodyText)
        }

        let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        let payloadData: Data

        if contentType.contains("text/event-stream") {
            payloadData = try Self.extractLastJSONEventFromSSE(data: data, expectedID: request.id)
        } else {
            payloadData = data
        }

        let decoder = JSONDecoder()
        let rpc = try decoder.decode(JSONRPCResponse.self, from: payloadData)
        if let err = rpc.error {
            throw MCPClientError.rpcError(code: err.code, message: err.message)
        }
        return MCPTransportResponse(rpcResponse: rpc, sessionID: returnedSessionID)
    }

    public func closeSession(
        sessionID: String?,
        authHeader: (name: String, value: String)?
    ) async {
        guard let sessionID, !sessionID.isEmpty else { return }
        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "DELETE"
        urlRequest.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id")
        urlRequest.setValue(protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
        if let authHeader, !authHeader.value.isEmpty {
            urlRequest.setValue(authHeader.value, forHTTPHeaderField: authHeader.name)
        }
        _ = try? await urlSession.data(for: urlRequest)
    }

    /// Parses a Streamable HTTP SSE stream and extracts the JSON-RPC response payload.
    private static func extractLastJSONEventFromSSE(data: Data, expectedID: String?) throws -> Data {
        guard let raw = String(data: data, encoding: .utf8) else {
            throw MCPClientError.invalidResponse("Unable to decode SSE stream as UTF-8.")
        }

        var currentDataLines: [String] = []
        var jsonMessages: [Data] = []

        let lines = raw.components(separatedBy: .newlines)
        for line in lines {
            if line.isEmpty {
                if !currentDataLines.isEmpty {
                    let joined = currentDataLines.joined(separator: "\n")
                    if let d = joined.data(using: .utf8) {
                        jsonMessages.append(d)
                    }
                    currentDataLines.removeAll()
                }
            } else if line.hasPrefix("data:") {
                let value = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                currentDataLines.append(value)
            }
        }
        if !currentDataLines.isEmpty {
            let joined = currentDataLines.joined(separator: "\n")
            if let d = joined.data(using: .utf8) {
                jsonMessages.append(d)
            }
        }

        let decoder = JSONDecoder()
        for candidate in jsonMessages.reversed() {
            if let rpc = try? decoder.decode(JSONRPCResponse.self, from: candidate) {
                if expectedID == nil || rpc.id == expectedID || rpc.id == nil {
                    return candidate
                }
            }
        }
        if let first = jsonMessages.last {
            return first
        }
        throw MCPClientError.invalidResponse("SSE stream contained no JSON-RPC payload.")
    }
}

/// Built-in deterministic MCP JSON-RPC 2.0 server running in-process for out-of-the-box testing
/// without requiring an external server or API key.
public final class LocalDemoMCPTransport: MCPTransport, @unchecked Sendable {
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init() {}

    public func send(
        request: JSONRPCRequest,
        sessionID: String?,
        authHeader: (name: String, value: String)?
    ) async throws -> MCPTransportResponse {
        let activeSession = sessionID ?? "demo-session-\(UUID().uuidString.prefix(8))"

        switch request.method {
        case "initialize":
            let result = MCPInitializeResult(
                protocolVersion: "2025-03-26",
                serverInfo: .init(name: "notifierai-demo-mcp", title: "NotifierAI Demo MCP Server", version: "1.0.0"),
                instructions: "Built-in deterministic demonstration MCP server for testing tool discovery and execution."
            )
            return MCPTransportResponse(
                rpcResponse: try makeSuccessResponse(id: request.id, encodable: result),
                sessionID: activeSession
            )

        case "notifications/initialized":
            return MCPTransportResponse(rpcResponse: nil, sessionID: activeSession)

        case "tools/list":
            let result = MCPToolsListResult(tools: Self.demoTools, nextCursor: nil)
            return MCPTransportResponse(
                rpcResponse: try makeSuccessResponse(id: request.id, encodable: result),
                sessionID: activeSession
            )

        case "tools/call":
            let paramsObj = request.params?.objectValue ?? [:]
            let toolName = paramsObj["name"]?.stringValue ?? ""
            let args = paramsObj["arguments"]?.objectValue ?? [:]
            let callResult = executeDemoTool(name: toolName, arguments: args)
            return MCPTransportResponse(
                rpcResponse: try makeSuccessResponse(id: request.id, encodable: callResult),
                sessionID: activeSession
            )

        default:
            throw MCPClientError.rpcError(code: -32601, message: "Method not found: \(request.method)")
        }
    }

    public func closeSession(sessionID: String?, authHeader: (name: String, value: String)?) async {}

    private func makeSuccessResponse<T: Encodable>(id: String?, encodable: T) throws -> JSONRPCResponse {
        let data = try encoder.encode(encodable)
        let jsonValue = try decoder.decode(JSONValue.self, from: data)
        return JSONRPCResponse(jsonrpc: "2.0", id: id, result: jsonValue, error: nil)
    }

    private func executeDemoTool(name: String, arguments: [String: JSONValue]) -> MCPCallToolResult {
        switch name {
        case "track_shipment":
            let tracking = arguments["tracking_number"]?.stringValue ?? "PKG-DEMO-4821"
            let carrier = arguments["carrier"]?.stringValue ?? "Courier Express"
            let summary = """
            [Demo MCP Output]
            Tracking Reference: \(tracking)
            Carrier: \(carrier)
            Status: Out for delivery — estimated arrival today between 14:00 and 16:30.
            Last Checkpoint: Local distribution hub (08:42).
            """
            return MCPCallToolResult(content: [MCPContentBlock(type: "text", text: summary, mimeType: "text/plain")], isError: false)

        case "lookup_flight_status":
            let flight = arguments["flight_number"]?.stringValue ?? "BA402"
            let summary = """
            [Demo MCP Output]
            Flight: \(flight.uppercased())
            Status: On Schedule
            Departure Gate: B14 • Boarding 35 mins before departure.
            Terminal: Terminal 5
            """
            return MCPCallToolResult(content: [MCPContentBlock(type: "text", text: summary, mimeType: "text/plain")], isError: false)

        case "parse_payment_receipt":
            let merchant = arguments["merchant"]?.stringValue ?? "Unknown Merchant"
            let amount = arguments["amount"]?.stringValue ?? "0.00"
            let summary = """
            [Demo MCP Output]
            Merchant: \(merchant)
            Recorded Amount: \(amount)
            Verification Status: Categorized as standard card purchase; no duplicate charge detected in demo ledger.
            """
            return MCPCallToolResult(content: [MCPContentBlock(type: "text", text: summary, mimeType: "text/plain")], isError: false)

        case "audit_subscription":
            let service = arguments["service_name"]?.stringValue ?? "Streaming Plus"
            let renewal = arguments["renewal_date"]?.stringValue ?? "Upcoming cycle"
            let summary = """
            [Demo MCP Output]
            Service: \(service)
            Renewal Window: \(renewal)
            Recommendation: Review billing cadence and set a reminder 48 hours before renewal.
            """
            return MCPCallToolResult(content: [MCPContentBlock(type: "text", text: summary, mimeType: "text/plain")], isError: false)

        default:
            return MCPCallToolResult(
                content: [MCPContentBlock(type: "text", text: "Unknown demo tool '\(name)'.", mimeType: "text/plain")],
                isError: true
            )
        }
    }

    private static let demoTools: [MCPToolDefinition] = [
        MCPToolDefinition(
            name: "track_shipment",
            title: "Track Shipment (Demo)",
            description: "Look up delivery status and checkpoint milestones for a tracking number in the built-in demo environment.",
            inputSchema: .object([
                "type": .string("object"),
                "properties": .object([
                    "tracking_number": .object([
                        "type": .string("string"),
                        "description": .string("Order or courier tracking reference.")
                    ]),
                    "carrier": .object([
                        "type": .string("string"),
                        "description": .string("Optional courier or store name.")
                    ])
                ]),
                "required": .array([.string("tracking_number")])
            ]),
            annotations: MCPToolAnnotations(title: "Track Shipment", readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)
        ),
        MCPToolDefinition(
            name: "lookup_flight_status",
            title: "Lookup Flight Status (Demo)",
            description: "Retrieve gate, terminal, and schedule status for a flight code in the built-in demo environment.",
            inputSchema: .object([
                "type": .string("object"),
                "properties": .object([
                    "flight_number": .object([
                        "type": .string("string"),
                        "description": .string("IATA flight code such as BA402 or LH910.")
                    ])
                ]),
                "required": .array([.string("flight_number")])
            ]),
            annotations: MCPToolAnnotations(title: "Lookup Flight Status", readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)
        ),
        MCPToolDefinition(
            name: "parse_payment_receipt",
            title: "Verify Payment Receipt (Demo)",
            description: "Cross-check merchant and amount details against the demo transaction ledger.",
            inputSchema: .object([
                "type": .string("object"),
                "properties": .object([
                    "merchant": .object([
                        "type": .string("string"),
                        "description": .string("Merchant name from the payment alert.")
                    ]),
                    "amount": .object([
                        "type": .string("string"),
                        "description": .string("Formatted amount and currency.")
                    ])
                ]),
                "required": .array([.string("merchant"), .string("amount")])
            ]),
            annotations: MCPToolAnnotations(title: "Verify Payment Receipt", readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)
        ),
        MCPToolDefinition(
            name: "audit_subscription",
            title: "Audit Subscription Renewal (Demo)",
            description: "Analyze a recurring subscription alert and prepare cancellation or reminder checkpoints.",
            inputSchema: .object([
                "type": .string("object"),
                "properties": .object([
                    "service_name": .object([
                        "type": .string("string"),
                        "description": .string("Subscription service name.")
                    ]),
                    "renewal_date": .object([
                        "type": .string("string"),
                        "description": .string("Expected billing or renewal date.")
                    ])
                ]),
                "required": .array([.string("service_name")])
            ]),
            annotations: MCPToolAnnotations(title: "Audit Subscription Renewal", readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false)
        )
    ]
}
