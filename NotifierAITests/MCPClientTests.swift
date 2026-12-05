import XCTest
@testable import NotifierAI

@MainActor
final class MCPClientTests: XCTestCase {
    func testLocalDemoMCPServerConnectsDiscoversAndExecutesTools() async throws {
        let store = LocalStore(inMemory: true)
        let client = MCPClientService(store: store, seedDemoIfEmpty: true)

        await client.connectAutoStartServers()
        guard let demoServer = client.servers.first else {
            return XCTFail("Expected seeded demo MCP server")
        }

        XCTAssertTrue(client.connectionStates[demoServer.id]?.isConnected == true)
        let tools = client.discoveredTools[demoServer.id] ?? []
        XCTAssertGreaterThanOrEqual(tools.count, 4)
        XCTAssertTrue(tools.contains(where: { $0.name == "track_shipment" }))

        let result = try await client.callTool(
            serverID: demoServer.id,
            toolName: "track_shipment",
            arguments: ["tracking_number": .string("PKG-9042")]
        )
        XCTAssertNotEqual(result.isError, true)
        XCTAssertTrue(result.combinedText.contains("PKG-9042"))
    }

    func testDisabledToolCannotBeExecuted() async throws {
        let store = LocalStore(inMemory: true)
        let client = MCPClientService(store: store, seedDemoIfEmpty: true)
        await client.connectAutoStartServers()

        guard let demoServer = client.servers.first else {
            return XCTFail("Expected seeded demo MCP server")
        }

        client.setToolEnabled(false, toolName: "track_shipment", serverID: demoServer.id)
        XCTAssertFalse(client.isToolEnabled("track_shipment", serverID: demoServer.id))

        do {
            _ = try await client.callTool(
                serverID: demoServer.id,
                toolName: "track_shipment",
                arguments: ["tracking_number": .string("PKG-1")]
            )
            XCTFail("Expected toolDisabled error")
        } catch let error as MCPClientError {
            if case .toolDisabled(let name) = error {
                XCTAssertEqual(name, "track_shipment")
            } else {
                XCTFail("Unexpected MCPClientError: \(error)")
            }
        }
    }
}
