import XCTest
@testable import NotifierAI

final class NotificationIntelligenceTests: XCTestCase {
    func testDeliveryNotificationClassificationAndEntityExtraction() async throws {
        let provider = LocalRuleBasedProvider()
        let notification = IngestedNotification(
            sourceAppName: "Uber Eats",
            title: "Courier arriving soon",
            body: "Order #ORD-4821 ($28.50) from Bistro Verde is arriving today. Track at https://example.com/track/4821.",
            sourceKind: .simulator
        )

        let analysis = try await provider.analyzeNotification(
            notification,
            context: AIAnalysisContext(availableApps: [], activeIntegrations: [])
        )

        XCTAssertEqual(analysis.category, .foodAndDelivery)
        XCTAssertEqual(analysis.detectedIntent, .trackDelivery)
        XCTAssertTrue(analysis.entities.contains(where: { $0.kind == .amount && $0.value.contains("28.50") }))
        XCTAssertTrue(analysis.entities.contains(where: { $0.kind == .trackingCode && $0.value.contains("ORD-4821") }))
        XCTAssertTrue(analysis.entities.contains(where: { $0.kind == .url }))
    }

    func testFlightNotificationDetectsFlightCodeAndTravelCategory() async throws {
        let provider = LocalRuleBasedProvider()
        let notification = IngestedNotification(
            sourceAppName: "Flighty",
            title: "Gate assigned for BA402",
            body: "Flight BA402 departs from Gate B14 tomorrow at 9:15 AM.",
            sourceKind: .simulator
        )

        let analysis = try await provider.analyzeNotification(
            notification,
            context: AIAnalysisContext(availableApps: [], activeIntegrations: [])
        )

        XCTAssertEqual(analysis.category, .travel)
        XCTAssertEqual(analysis.detectedIntent, .trackFlight)
        XCTAssertTrue(analysis.entities.contains(where: { $0.kind == .flightCode && $0.value == "BA402" }))
    }

    func testClaudeProviderDisabledInPhase1() {
        let claude = ClaudeProvider()
        XCTAssertFalse(claude.isAvailable)
        XCTAssertTrue(LocalRuleBasedProvider().isAvailable)
    }
}
