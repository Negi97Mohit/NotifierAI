import XCTest
@testable import NotifierAI

final class ProductionArchitectureTests: XCTestCase {
    func testMCPArgumentCoercionMatchesSchemaTypes() {
        let schema: JSONValue = .object([
            "type": .string("object"),
            "properties": .object([
                "flight_number": .object(["type": .string("string")]),
                "days_ahead": .object(["type": .string("integer")]),
                "confidence": .object(["type": .string("number")]),
                "include_gates": .object(["type": .string("boolean")])
            ])
        ])
        let tool = MCPToolDefinition(
            name: "lookup_flight",
            title: "Lookup Flight",
            description: nil,
            inputSchema: schema,
            annotations: nil
        )

        let coerced = ActionEngine.coerceMCPArguments([
            "flight_number": "BA402",
            "days_ahead": "3",
            "confidence": "0.95",
            "include_gates": "true"
        ], tool: tool)

        XCTAssertEqual(coerced["flight_number"], .string("BA402"))
        XCTAssertEqual(coerced["days_ahead"], .integer(3))
        XCTAssertEqual(coerced["confidence"], .number(0.95))
        XCTAssertEqual(coerced["include_gates"], .bool(true))
    }

    func testRESTAPIServiceTemplatingAndJSONExtraction() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockRESTURLProtocol.self]
        let session = URLSession(configuration: config)

        let keychain = KeychainStore(service: "com.notifierai.tests.rest.\(UUID().uuidString)")
        let account = "test.token.\(UUID().uuidString)"
        try keychain.save("secret-token-123", for: account)
        defer { try? keychain.delete(account: account) }

        MockRESTURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret-token-123")
            XCTAssertEqual(request.url?.absoluteString, "https://api.example.com/orders/ORD-99")
            let responseJSON = """
            {"orderId":"ORD-99","status":"shipped","etaHours":4}
            """.data(using: .utf8)!
            let http = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (http, responseJSON)
        }

        let service = RESTAPIService(session: session, keychain: keychain)
        let restConfig = RESTEndpointConfig(
            method: .post,
            bodyTemplate: #"{"tracking":"{{tracking}}"}"#,
            authHeaderName: "Authorization",
            keychainAccountID: account
        )

        let result = try await service.execute(
            endpointTemplate: "https://api.example.com/orders/{{order_id}}",
            config: restConfig,
            authRequirement: .bearerToken,
            parameters: ["order_id": "ORD-99", "tracking": "PKG-123"]
        )

        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.statusCode, 200)
        XCTAssertTrue(result.extractedFields.contains(where: { $0.key == "status" && $0.value == "shipped" }))
        XCTAssertTrue(result.extractedFields.contains(where: { $0.key == "etaHours" && $0.value == "4" }))
    }

    func testAppStoreLookupParsesIDAndITunesPayload() throws {
        let extracted = AppStoreLookupService.extractAppStoreID(from: "https://apps.apple.com/us/app/slack/id618783545")
        XCTAssertEqual(extracted, "618783545")

        let payload = """
        {
          "resultCount": 1,
          "results": [
            {
              "trackId": 618783545,
              "trackName": "Slack",
              "bundleId": "com.tinyspeck.chatlyio",
              "sellerName": "Slack Technologies",
              "primaryGenreName": "Productivity",
              "description": "Team collaboration.",
              "trackViewUrl": "https://apps.apple.com/us/app/slack/id618783545"
            }
          ]
        }
        """.data(using: .utf8)!

        let parsed = try AppStoreLookupService.parseITunesResponse(data: payload)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].bundleIdentifier, "com.tinyspeck.chatlyio")
        XCTAssertEqual(parsed[0].mappedCategory, .productivity)
        XCTAssertEqual(parsed[0].suggestedScheme, "slack://")
    }

    @MainActor
    func testWorkflowEngineApprovalAndOutputChaining() async {
        let container = AppContainer(inMemory: true)
        await container.bootstrap()

        guard let demoServer = container.mcpClient.servers.first else {
            return XCTFail("Expected demo MCP server")
        }

        let step1 = WorkflowStepDefinition(
            title: "Track Order",
            subtitle: "MCP shipment lookup",
            appID: "notifierai.demo_mcp_hub",
            appName: "Demo Hub",
            capability: AppCapability(
                id: "test.wf.step1",
                title: "Track Shipment",
                summary: "Track shipment via MCP",
                integrationType: .mcp,
                actionIdentifier: "mcp.tool.\(demoServer.id.uuidString).track_shipment",
                sensitivity: .readOnly,
                isVerifiedExecutable: true
            ),
            parameters: ["tracking_number": "PKG-777"]
        )

        let step2 = WorkflowStepDefinition(
            title: "Verify Unconnected Step",
            subtitle: "Requires approval then reports unsupported cleanly",
            appID: "app.slack",
            appName: "Slack",
            capability: AppCapability(
                id: "test.wf.step2",
                title: "Post Summary",
                summary: "Sensitive step",
                integrationType: .restAPI,
                actionIdentifier: "rest.unconnected",
                sensitivity: .sensitive,
                isVerifiedExecutable: false
            ),
            parameters: ["notes": "{{prev.output}}"]
        )

        let plan = WorkflowPlan(
            title: "Test Multi-Step Pipeline",
            summary: "Verifies step chaining and approval pause",
            steps: [step1, step2]
        )

        let resolvedBefore = container.workflowEngine.resolveTemplateParameters(["notes": "{{prev.output}}"], currentIndex: 1)
        XCTAssertEqual(resolvedBefore["notes"], "")

        container.workflowEngine.prepareSession(plan: plan)
        await container.workflowEngine.startExecution()

        // Step 1 (readOnly) executes immediately; Step 2 (sensitive) pauses for approval
        XCTAssertEqual(container.workflowEngine.stepStates[0].status, .succeeded)
        XCTAssertEqual(container.workflowEngine.awaitingApprovalIndex, 1)

        let resolvedAfter = container.workflowEngine.resolveTemplateParameters(["notes": "{{prev.output}}"], currentIndex: 1)
        XCTAssertTrue(resolvedAfter["notes"]?.contains("PKG-777") ?? false)

        await container.workflowEngine.approveCurrentStep()
        XCTAssertNil(container.workflowEngine.awaitingApprovalIndex)
        XCTAssertFalse(container.workflowEngine.isRunning)
        XCTAssertEqual(container.workflowEngine.stepStates[1].status, .failed)
    }

    @MainActor
    func testAppDiscoveryRespectsApple50SchemeCapAndManifestCount() {
        let container = AppContainer(inMemory: true)
        XCTAssertLessThanOrEqual(container.discoveryService.declaredQuerySchemes.count, AppDiscoveryService.appleSchemeLimit)
        XCTAssertGreaterThanOrEqual(container.discoveryService.apps.count, 50)
        XCTAssertFalse(container.discoveryService.apps.contains(where: { $0.id == "notifierai.demo_mcp_hub" }))
        XCTAssertTrue(container.discoveryService.apps.contains(where: { $0.brandTintHex != nil }))
    }

    @MainActor
    func testPermissionManagerOnboardingPersistence() {
        let suiteName = "com.notifierai.tests.onboarding.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = PermissionManager(defaults: defaults)
        XCTAssertFalse(manager.hasCompletedOnboarding)
        manager.completeOnboarding()
        XCTAssertTrue(manager.hasCompletedOnboarding)
        manager.resetOnboarding()
        XCTAssertFalse(manager.hasCompletedOnboarding)
    }
}

private final class MockRESTURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
