import Foundation

/// How a notification entered NotifierAI.
public enum NotificationSourceKind: String, Codable, CaseIterable, Sendable {
    case simulator = "Simulation Studio"
    case userPaste = "Manual Paste"
    case localNotification = "Local UNNotification"
    case shortcutsTrigger = "Shortcuts / App Intent"
}

/// Entity types extracted locally via NaturalLanguage, NSDataDetector, and deterministic rules.
public enum EntityKind: String, Codable, Hashable, Sendable {
    case date = "Date & Time"
    case amount = "Amount & Currency"
    case url = "URL"
    case person = "Person"
    case organization = "Organization"
    case location = "Location"
    case trackingCode = "Tracking / Reference"
    case flightCode = "Flight Number"
}

public struct ExtractedEntity: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let kind: EntityKind
    public let value: String
    public let normalizedISO8601: String?

    public init(
        id: UUID = UUID(),
        kind: EntityKind,
        value: String,
        normalizedISO8601: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.value = value
        self.normalizedISO8601 = normalizedISO8601
    }
}

/// Deterministic intent labels detected without an LLM.
public enum DetectedIntent: String, Codable, Sendable {
    case trackDelivery = "Track Delivery"
    case verifyPayment = "Verify Payment"
    case scheduleMeeting = "Schedule / Check Calendar"
    case trackFlight = "Track Flight"
    case replyToMessage = "Respond to Message"
    case trackShoppingOrder = "Track Order"
    case reviewSubscription = "Review Subscription Renewal"
    case createReminder = "Create Follow-up Reminder"
    case generalInformation = "Informational"
}

/// Contextual action suggestion derived from notification analysis + IntegrationRegistry.
public struct ActionSuggestion: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let reason: String
    public let appID: String
    public let appName: String
    public let capability: AppCapability
    public let prefilledParameters: [String: String]
    public let isAvailableNow: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        reason: String,
        appID: String,
        appName: String,
        capability: AppCapability,
        prefilledParameters: [String: String] = [:],
        isAvailableNow: Bool
    ) {
        self.id = id
        self.title = title
        self.reason = reason
        self.appID = appID
        self.appName = appName
        self.capability = capability
        self.prefilledParameters = prefilledParameters
        self.isAvailableNow = isAvailableNow
    }
}

/// Result produced by any `AIProvider` implementation (deterministic local rules today, Claude later).
public struct NotificationAnalysis: Codable, Hashable, Sendable {
    public let providerName: String
    public let category: AppCategory
    public let detectedIntent: DetectedIntent
    public let confidence: Double
    public let summary: String
    public let extractedText: String
    public let entities: [ExtractedEntity]
    public let matchedKeywords: [String]
    public let suggestions: [ActionSuggestion]
    public let analyzedAt: Date

    public init(
        providerName: String,
        category: AppCategory,
        detectedIntent: DetectedIntent,
        confidence: Double,
        summary: String,
        extractedText: String,
        entities: [ExtractedEntity],
        matchedKeywords: [String],
        suggestions: [ActionSuggestion],
        analyzedAt: Date = Date()
    ) {
        self.providerName = providerName
        self.category = category
        self.detectedIntent = detectedIntent
        self.confidence = confidence
        self.summary = summary
        self.extractedText = extractedText
        self.entities = entities
        self.matchedKeywords = matchedKeywords
        self.suggestions = suggestions
        self.analyzedAt = analyzedAt
    }
}

/// A notification record ingested into NotifierAI for classification and action routing.
public struct IngestedNotification: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let sourceAppName: String
    public let title: String
    public let body: String
    public let receivedAt: Date
    public let sourceKind: NotificationSourceKind
    public var analysis: NotificationAnalysis?

    public init(
        id: UUID = UUID(),
        sourceAppName: String,
        title: String,
        body: String,
        receivedAt: Date = Date(),
        sourceKind: NotificationSourceKind,
        analysis: NotificationAnalysis? = nil
    ) {
        self.id = id
        self.sourceAppName = sourceAppName
        self.title = title
        self.body = body
        self.receivedAt = receivedAt
        self.sourceKind = sourceKind
        self.analysis = analysis
    }
}
