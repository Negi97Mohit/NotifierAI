import Foundation
import Observation

public enum ClaudeModelOption: String, CaseIterable, Identifiable, Sendable {
    case claudeSonnet46 = "claude-sonnet-4-6"
    case claudeOpus46 = "claude-opus-4-6"
    case claudeHaiku45 = "claude-haiku-4-5"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .claudeSonnet46: return "Claude Sonnet 4.6 (Balanced)"
        case .claudeOpus46: return "Claude Opus 4.6 (Complex Reasoning)"
        case .claudeHaiku45: return "Claude Haiku 4.5 (Fast)"
        }
    }
}

public enum ClaudeConnectionStatus: Equatable, Sendable {
    case notConfigured
    case keySavedPhase1LocalActive
    case invalidKeyFormat(String)

    public var label: String {
        switch self {
        case .notConfigured: return "Not Configured"
        case .keySavedPhase1LocalActive: return "Key Saved (Phase 2 Ready)"
        case .invalidKeyFormat: return "Invalid Format"
        }
    }
}

/// Manages optional Claude API configuration in Keychain without requiring an API key
/// or executing paid external API calls in Phase 1.
@MainActor
@Observable
public final class ClaudeConfigService {
    private let keychain: KeychainStore
    private let defaults: UserDefaults

    private let apiKeyAccount = "claude.anthropic.api_key"
    private let selectedModelKey = "claude.selected_model"

    public var selectedModel: ClaudeModelOption {
        didSet {
            defaults.set(selectedModel.rawValue, forKey: selectedModelKey)
        }
    }

    public private(set) var hasStoredKey: Bool = false
    public private(set) var connectionStatus: ClaudeConnectionStatus = .notConfigured
    public private(set) var lastTestMessage: String?

    public init(keychain: KeychainStore = .shared, defaults: UserDefaults = .standard) {
        self.keychain = keychain
        self.defaults = defaults
        let savedModel = defaults.string(forKey: selectedModelKey)
        self.selectedModel = savedModel.flatMap(ClaudeModelOption.init(rawValue:)) ?? .claudeSonnet46
        refreshStatus()
    }

    public func refreshStatus() {
        let key = keychain.read(account: apiKeyAccount)
        if let key, !key.isEmpty {
            hasStoredKey = true
            connectionStatus = .keySavedPhase1LocalActive
        } else {
            hasStoredKey = false
            connectionStatus = .notConfigured
        }
    }

    public func saveAPIKey(_ rawKey: String) throws {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            try removeAPIKey()
            return
        }
        try keychain.save(trimmed, for: apiKeyAccount)
        refreshStatus()
        lastTestMessage = "API key saved securely in iOS Keychain. Phase 1 continues running locally."
    }

    public func removeAPIKey() throws {
        try keychain.delete(account: apiKeyAccount)
        refreshStatus()
        lastTestMessage = "Claude API key removed from Keychain."
    }

    /// Validates local configuration state without performing external paid API calls in Phase 1.
    public func runConfigurationCheck() -> String {
        guard let stored = keychain.read(account: apiKeyAccount), !stored.isEmpty else {
            connectionStatus = .notConfigured
            let msg = "Claude is not configured. No API key is stored; Local Rule-Based Engine handles all features."
            lastTestMessage = msg
            return msg
        }

        if !stored.hasPrefix("sk-ant-") || stored.count < 20 {
            connectionStatus = .invalidKeyFormat("Expected an Anthropic key beginning with 'sk-ant-'.")
            let msg = "Stored key does not match expected 'sk-ant-...' format. Live Claude calls are disabled in Phase 1."
            lastTestMessage = msg
            return msg
        }

        connectionStatus = .keySavedPhase1LocalActive
        let msg = "Keychain credential verified locally for \(selectedModel.displayName). Live Anthropic API requests are intentionally deferred to Phase 2."
        lastTestMessage = msg
        return msg
    }
}
