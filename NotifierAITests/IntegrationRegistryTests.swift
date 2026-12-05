import XCTest
@testable import NotifierAI

@MainActor
final class IntegrationRegistryTests: XCTestCase {
    func testManualAppRegistrationAndMultiIntegrationBinding() {
        let container = AppContainer(inMemory: true)
        let app = container.discoveryService.registerManualApp(
            name: "Custom Courier",
            bundleIdentifier: "com.custom.courier",
            urlScheme: "customcourier://",
            category: .shopping,
            summary: "Custom parcel app",
            documentationURL: nil,
            keywords: ["parcel", "delivery"]
        )

        container.integrationRegistry.addCustomIntegration(
            appID: app.id,
            appName: app.name,
            serviceName: "Courier Shortcut",
            integrationType: .shortcuts,
            shortcutName: "Track Parcel",
            capabilityTitle: "Run Track Parcel Shortcut",
            capabilitySummary: "Shortcut workflow"
        )

        let attached = container.integrationRegistry.integrations(forAppID: app.id)
        XCTAssertGreaterThanOrEqual(attached.count, 2)
        XCTAssertTrue(attached.contains(where: { $0.integrationType == .urlScheme }))
        XCTAssertTrue(attached.contains(where: { $0.integrationType == .shortcuts }))
    }
}
