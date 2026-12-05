import XCTest
@testable import NotifierAI

@MainActor
final class ActionEngineTests: XCTestCase {
    func testUnverifiedCapabilityReturnsUnsupportedWithoutSimulatingSuccess() async {
        let container = AppContainer(inMemory: true)
        let unverifiedCapability = AppCapability(
            id: "fake.cancel",
            title: "Cancel Order",
            summary: "Not connected",
            integrationType: .restAPI,
            actionIdentifier: "rest.cancel",
            sensitivity: .sensitive,
            isVerifiedExecutable: false
        )

        let request = ActionRequest(
            appID: "app.ubereats",
            appName: "Uber Eats",
            capability: unverifiedCapability
        )

        let outcome = await container.actionEngine.execute(request)
        XCTAssertEqual(outcome.status, .unsupported)
        XCTAssertFalse(container.actionEngine.activityLog.isEmpty)
    }

    func testMCPToolExecutionThroughActionEngineRecordsActivity() async {
        let container = AppContainer(inMemory: true)
        await container.bootstrap()

        guard let demoServer = container.mcpClient.servers.first else {
            return XCTFail("Expected demo MCP server")
        }

        let capability = AppCapability(
            id: "mcp.\(demoServer.id.uuidString).lookup_flight_status",
            title: "Lookup Flight Status",
            summary: "Demo flight tool",
            integrationType: .mcp,
            actionIdentifier: "mcp.tool.\(demoServer.id.uuidString).lookup_flight_status",
            sensitivity: .readOnly,
            isVerifiedExecutable: true
        )

        let request = ActionRequest(
            appID: "notifierai.demo_mcp_hub",
            appName: "NotifierAI Demo MCP Server",
            capability: capability,
            parameters: ["flight_number": "BA402"]
        )

        let outcome = await container.actionEngine.execute(request)
        XCTAssertEqual(outcome.status, .succeeded)
        XCTAssertTrue(outcome.outputPayload?.contains("BA402") ?? false)
        XCTAssertTrue(container.actionEngine.activityLog.contains(where: { $0.kind == .mcpToolCall }))
    }
}
