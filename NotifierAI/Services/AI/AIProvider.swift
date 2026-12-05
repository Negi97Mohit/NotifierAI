import Foundation

public struct AIProviderCapabilities: Sendable {
    public let supportsNaturalLanguageReasoning: Bool
    public let supportsDynamicToolSelection: Bool
    public let requiresAPIKey: Bool
    public let runsOnDevice: Bool
}

public struct AIAnalysisContext: Sendable {
    public let availableApps: [AppProfile]
    public let activeIntegrations: [RegisteredIntegration]

    public init(availableApps: [AppProfile], activeIntegrations: [RegisteredIntegration]) {
        self.availableApps = availableApps
        self.activeIntegrations = activeIntegrations
    }
}

/// Core intelligence abstraction allowing deterministic rule-based processing today
/// and Claude or on-device LLM orchestration later without refactoring UI or engines.
public protocol AIProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    var isAvailable: Bool { get }
    var capabilities: AIProviderCapabilities { get }

    func analyzeNotification(
        _ notification: IngestedNotification,
        context: AIAnalysisContext
    ) async throws -> NotificationAnalysis
}

/// Deterministic, zero-API-key intelligence provider powered by NaturalLanguage,
/// NSDataDetector, keyword scoring, and IntegrationRegistry capability matching.
public final class LocalRuleBasedProvider: AIProvider, @unchecked Sendable {
    public let id = "local.rule_based"
    public let displayName = "Local Rule-Based Engine"
    public let isAvailable = true
    public let capabilities = AIProviderCapabilities(
        supportsNaturalLanguageReasoning: false,
        supportsDynamicToolSelection: false,
        requiresAPIKey: false,
        runsOnDevice: true
    )

    private let analyzer = DeterministicNotificationAnalyzer()

    public init() {}

    public func analyzeNotification(
        _ notification: IngestedNotification,
        context: AIAnalysisContext
    ) async throws -> NotificationAnalysis {
        analyzer.analyze(notification: notification, context: context, providerName: displayName)
    }
}

/// Future Claude integration provider.
/// Phase 1 does not make live Claude API requests; this provider defines the exact seam
/// where Anthropic Messages + MCP tool-use orchestration will plug in later.
public final class ClaudeProvider: AIProvider, @unchecked Sendable {
    public let id = "anthropic.claude"
    public let displayName = "Claude (Future Phase)"
    public let capabilities = AIProviderCapabilities(
        supportsNaturalLanguageReasoning: true,
        supportsDynamicToolSelection: true,
        requiresAPIKey: true,
        runsOnDevice: false
    )

    private let keychain: KeychainStore
    private let apiKeyAccount = "claude.anthropic.api_key"

    public init(keychain: KeychainStore = .shared) {
        self.keychain = keychain
    }

    public var isAvailable: Bool {
        // Phase 1 intentionally disables live Claude API execution even if a key is stored.
        false
    }

    public var hasAPIKeyStored: Bool {
        keychain.hasValue(account: apiKeyAccount)
    }

    public func analyzeNotification(
        _ notification: IngestedNotification,
        context: AIAnalysisContext
    ) async throws -> NotificationAnalysis {
        throw NSError(
            domain: "NotifierAI.AIProvider",
            code: 501,
            userInfo: [
                NSLocalizedDescriptionKey: "Claude API integration is scheduled for Phase 2. Local Rule-Based Engine is active and requires no API key."
            ]
        )
    }
}

/// Placeholder for future on-device Foundation / local weight models.
public final class FutureLocalModelProvider: AIProvider, @unchecked Sendable {
    public let id = "local.foundation_model"
    public let displayName = "On-Device Model (Planned)"
    public let isAvailable = false
    public let capabilities = AIProviderCapabilities(
        supportsNaturalLanguageReasoning: true,
        supportsDynamicToolSelection: true,
        requiresAPIKey: false,
        runsOnDevice: true
    )

    public init() {}

    public func analyzeNotification(
        _ notification: IngestedNotification,
        context: AIAnalysisContext
    ) async throws -> NotificationAnalysis {
        throw NSError(
            domain: "NotifierAI.AIProvider",
            code: 501,
            userInfo: [
                NSLocalizedDescriptionKey: "On-device model provider is not yet enabled in Phase 1."
            ]
        )
    }
}
