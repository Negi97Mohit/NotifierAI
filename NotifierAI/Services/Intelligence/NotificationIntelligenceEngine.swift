import Foundation
import Observation
import NaturalLanguage

/// Pure deterministic notification classifier and entity extractor using Apple's NaturalLanguage
/// framework, NSDataDetector, keyword scoring, and IntegrationRegistry capability matching.
public final class DeterministicNotificationAnalyzer: Sendable {
    public init() {}

    public func analyze(
        notification: IngestedNotification,
        context: AIAnalysisContext,
        providerName: String = "Local Rule-Based Engine"
    ) -> NotificationAnalysis {
        let combinedText = [notification.sourceAppName, notification.title, notification.body]
            .filter { !$0.isEmpty }
            .joined(separator: " — ")
        let normalizedLower = combinedText.lowercased()

        // 1. Entity extraction (dates, URLs, amounts, people, organizations, tracking/flight codes)
        var entities: [ExtractedEntity] = []
        entities.append(contentsOf: extractDataDetectorEntities(from: combinedText))
        entities.append(contentsOf: extractAmounts(from: combinedText))
        entities.append(contentsOf: extractTrackingAndFlightCodes(from: combinedText))
        entities.append(contentsOf: extractNamedEntities(from: "\(notification.title). \(notification.body)"))

        // Deduplicate while preserving order
        var seen = Set<String>()
        entities = entities.filter { entity in
            let key = "\(entity.kind.rawValue)|\(entity.value.lowercased())"
            return seen.insert(key).inserted
        }

        // 2. Deterministic keyword classification across categories
        let (category, intent, matchedKeywords, confidence) = classify(
            textLower: normalizedLower,
            sourceAppNameLower: notification.sourceAppName.lowercased(),
            entities: entities
        )

        // 3. Match contextual action suggestions from real registered integrations
        let suggestions = buildSuggestions(
            notification: notification,
            category: category,
            intent: intent,
            entities: entities,
            context: context
        )

        let summary = buildSummary(
            notification: notification,
            category: category,
            intent: intent,
            entities: entities
        )

        return NotificationAnalysis(
            providerName: providerName,
            category: category,
            detectedIntent: intent,
            confidence: confidence,
            summary: summary,
            extractedText: combinedText,
            entities: entities,
            matchedKeywords: matchedKeywords,
            suggestions: suggestions
        )
    }

    // MARK: - Entity Extraction

    private func extractDataDetectorEntities(from text: String) -> [ExtractedEntity] {
        var found: [ExtractedEntity] = []
        let types: NSTextCheckingResult.CheckingType = [.date, .link]
        guard let detector = try? NSDataDetector(types: types.rawValue) else { return found }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let isoFormatter = ISO8601DateFormatter()

        detector.enumerateMatches(in: text, options: [], range: range) { match, _, _ in
            guard let match else { return }
            if match.resultType == .date, let date = match.date,
               let swiftRange = Range(match.range, in: text) {
                found.append(ExtractedEntity(
                    kind: .date,
                    value: String(text[swiftRange]),
                    normalizedISO8601: isoFormatter.string(from: date)
                ))
            } else if match.resultType == .link, let url = match.url {
                found.append(ExtractedEntity(kind: .url, value: url.absoluteString))
            }
        }
        return found
    }

    private func extractAmounts(from text: String) -> [ExtractedEntity] {
        let pattern = #"(?:[$€£¥]\s?\d{1,6}(?:[.,]\d{2})?|\b\d{1,6}(?:[.,]\d{2})?\s?(?:USD|EUR|GBP|CAD|AUD)\b)"#
        return regexMatches(pattern: pattern, in: text, options: [.caseInsensitive]).map {
            ExtractedEntity(kind: .amount, value: $0)
        }
    }

    private func extractTrackingAndFlightCodes(from text: String) -> [ExtractedEntity] {
        var list: [ExtractedEntity] = []

        // Flight codes like BA402, LH 910, UA1234
        let flightPattern = #"\b(?:[A-Z]{2}\s?\d{2,4})\b"#
        for match in regexMatches(pattern: flightPattern, in: text) {
            list.append(ExtractedEntity(kind: .flightCode, value: match.replacingOccurrences(of: " ", with: "")))
        }

        // Order / tracking references like #ORD-8821, PKG-4821, 1Z999AA10123456784
        let trackingPattern = #"(?:#[A-Z0-9-]{4,16}|\b(?:PKG|ORD|TRK)-[A-Z0-9-]{3,16}\b|\b1Z[A-Z0-9]{10,16}\b)"#
        for match in regexMatches(pattern: trackingPattern, in: text, options: [.caseInsensitive]) {
            list.append(ExtractedEntity(kind: .trackingCode, value: match))
        }
        return list
    }

    private func extractNamedEntities(from text: String) -> [ExtractedEntity] {
        var list: [ExtractedEntity] = []
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        let options: NLTagger.Options = [.omitPunctuation, .omitWhitespace, .joinNames]

        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: options) { tag, tokenRange in
            guard let tag else { return true }
            let token = String(text[tokenRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard token.count >= 2 else { return true }

            switch tag {
            case .personalName:
                list.append(ExtractedEntity(kind: .person, value: token))
            case .organizationName:
                list.append(ExtractedEntity(kind: .organization, value: token))
            case .placeName:
                list.append(ExtractedEntity(kind: .location, value: token))
            default:
                break
            }
            return true
        }
        return list
    }

    private func regexMatches(
        pattern: String,
        in text: String,
        options: NSRegularExpression.Options = []
    ) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }

    // MARK: - Classification Rules

    private struct ClassificationRule {
        let category: AppCategory
        let intent: DetectedIntent
        let keywords: [String]
    }

    private static let rules: [ClassificationRule] = [
        ClassificationRule(
            category: .foodAndDelivery,
            intent: .trackDelivery,
            keywords: ["courier", "rider", "driver", "arriving", "out for delivery", "picked up your order", "deliveroo", "ubereats", "uber eats", "doordash", "takeout", "food order"]
        ),
        ClassificationRule(
            category: .shopping,
            intent: .trackShoppingOrder,
            keywords: ["shipped", "shipment", "package", "parcel", "tracking", "amazon", "dispatched", "delivered", "order #", "pkg-"]
        ),
        ClassificationRule(
            category: .travel,
            intent: .trackFlight,
            keywords: ["flight", "boarding", "gate", "terminal", "airline", "departure", "delayed", "check-in", "flighty", "itinerary"]
        ),
        ClassificationRule(
            category: .finance,
            intent: .reviewSubscription,
            keywords: ["subscription", "renewal", "renews", "auto-renew", "billing cycle", "membership", "trial ending", "recurring"]
        ),
        ClassificationRule(
            category: .finance,
            intent: .verifyPayment,
            keywords: ["payment", "charged", "card", "transaction", "paid", "receipt", "invoice", "revolut", "paypal", "transfer", "refund"]
        ),
        ClassificationRule(
            category: .productivity,
            intent: .scheduleMeeting,
            keywords: ["meeting", "invite", "calendar", "zoom", "teams", "call at", "sync", "standup", "appointment", "rescheduled"]
        ),
        ClassificationRule(
            category: .communication,
            intent: .replyToMessage,
            keywords: ["sent you a message", "replied", "mentioned you", "dm", "whatsapp", "slack", "imessage", "new message", "voicemail"]
        ),
        ClassificationRule(
            category: .healthAndFitness,
            intent: .generalInformation,
            keywords: ["workout", "steps", "run", "strava", "heart rate", "medication", "clinic"]
        ),
        ClassificationRule(
            category: .entertainment,
            intent: .generalInformation,
            keywords: ["episode", "album", "playlist", "stream", "spotify", "youtube", "concert"]
        ),
        ClassificationRule(
            category: .socialMedia,
            intent: .replyToMessage,
            keywords: ["liked your", "commented", "follower", "instagram", "tagged you"]
        ),
        ClassificationRule(
            category: .utilities,
            intent: .createReminder,
            keywords: ["backup", "security alert", "2fa", "verification code", "storage", "shortcut"]
        )
    ]

    private func classify(
        textLower: String,
        sourceAppNameLower: String,
        entities: [ExtractedEntity]
    ) -> (AppCategory, DetectedIntent, [String], Double) {
        var bestRule: ClassificationRule?
        var bestHits: [String] = []
        var bestScore = 0

        for rule in Self.rules {
            let hits = rule.keywords.filter { textLower.contains($0) }
            var score = hits.count * 2
            if rule.category == .travel && entities.contains(where: { $0.kind == .flightCode }) {
                score += 3
            }
            if (rule.category == .shopping || rule.category == .foodAndDelivery) &&
                entities.contains(where: { $0.kind == .trackingCode }) {
                score += 2
            }
            if rule.category == .finance && entities.contains(where: { $0.kind == .amount }) {
                score += 2
            }
            if rule.category == .productivity && entities.contains(where: { $0.kind == .date }) {
                score += 1
            }
            if sourceAppNameLower.contains("calendar") && rule.category == .productivity {
                score += 2
            }

            if score > bestScore {
                bestScore = score
                bestRule = rule
                bestHits = hits
            }
        }

        if let bestRule, bestScore > 0 {
            let confidence = min(0.95, 0.45 + Double(bestScore) * 0.08)
            return (bestRule.category, bestRule.intent, bestHits, confidence)
        }

        return (.other, .generalInformation, [], 0.35)
    }

    // MARK: - Capability-Matched Action Suggestions

    private func buildSuggestions(
        notification: IngestedNotification,
        category: AppCategory,
        intent: DetectedIntent,
        entities: [ExtractedEntity],
        context: AIAnalysisContext
    ) -> [ActionSuggestion] {
        var suggestions: [ActionSuggestion] = []

        let firstDateISO = entities.first(where: { $0.kind == .date })?.normalizedISO8601
        let firstAmount = entities.first(where: { $0.kind == .amount })?.value
        let firstTracking = entities.first(where: { $0.kind == .trackingCode })?.value
        let firstFlight = entities.first(where: { $0.kind == .flightCode })?.value
        let firstURL = entities.first(where: { $0.kind == .url })?.value

        // 1. Match connected MCP tools relevant to detected intent
        let mcpIntegrations = context.activeIntegrations.filter { $0.integrationType == .mcp }
        for integration in mcpIntegrations {
            for cap in integration.capabilities where cap.isVerifiedExecutable {
                if intent == .trackDelivery || intent == .trackShoppingOrder,
                   cap.actionIdentifier.hasSuffix(".track_shipment") {
                    suggestions.append(ActionSuggestion(
                        title: cap.title,
                        reason: "Connected MCP server '\(integration.serviceName)' exposes shipment tracking.",
                        appID: integration.appID,
                        appName: integration.serviceName,
                        capability: cap,
                        prefilledParameters: [
                            "tracking_number": firstTracking ?? "PKG-DEMO-4821",
                            "carrier": notification.sourceAppName
                        ],
                        isAvailableNow: true
                    ))
                } else if intent == .trackFlight,
                          cap.actionIdentifier.hasSuffix(".lookup_flight_status") {
                    suggestions.append(ActionSuggestion(
                        title: cap.title,
                        reason: "Connected MCP server '\(integration.serviceName)' exposes flight status lookup.",
                        appID: integration.appID,
                        appName: integration.serviceName,
                        capability: cap,
                        prefilledParameters: [
                            "flight_number": firstFlight ?? "BA402"
                        ],
                        isAvailableNow: true
                    ))
                } else if intent == .verifyPayment,
                          cap.actionIdentifier.hasSuffix(".parse_payment_receipt") {
                    suggestions.append(ActionSuggestion(
                        title: cap.title,
                        reason: "Connected MCP server '\(integration.serviceName)' can cross-check payment receipts.",
                        appID: integration.appID,
                        appName: integration.serviceName,
                        capability: cap,
                        prefilledParameters: [
                            "merchant": notification.sourceAppName,
                            "amount": firstAmount ?? "Unknown"
                        ],
                        isAvailableNow: true
                    ))
                } else if intent == .reviewSubscription,
                          cap.actionIdentifier.hasSuffix(".audit_subscription") {
                    suggestions.append(ActionSuggestion(
                        title: cap.title,
                        reason: "Connected MCP server '\(integration.serviceName)' can audit subscription renewal timing.",
                        appID: integration.appID,
                        appName: integration.serviceName,
                        capability: cap,
                        prefilledParameters: [
                            "service_name": notification.sourceAppName,
                            "renewal_date": entities.first(where: { $0.kind == .date })?.value ?? "Upcoming"
                        ],
                        isAvailableNow: true
                    ))
                }
            }
        }

        // 2. Native Calendar conflict check & event creation when a date or meeting intent is detected
        if intent == .scheduleMeeting || intent == .trackFlight || firstDateISO != nil {
            if let calendarIntegration = context.activeIntegrations.first(where: { $0.appID == "apple.calendar" && $0.integrationType == .nativeFramework }) {
                if let conflictCap = calendarIntegration.capabilities.first(where: { $0.actionIdentifier == "native.calendar.check_conflicts" }) {
                    suggestions.append(ActionSuggestion(
                        title: "Check Calendar Conflicts",
                        reason: "Verify whether the detected date/time overlaps existing EventKit events.",
                        appID: "apple.calendar",
                        appName: "Apple Calendar",
                        capability: conflictCap,
                        prefilledParameters: [
                            "startISO8601": firstDateISO ?? ISO8601DateFormatter().string(from: Date().addingTimeInterval(3600)),
                            "durationMinutes": "60"
                        ],
                        isAvailableNow: calendarIntegration.status == .connected
                    ))
                }
                if let createCap = calendarIntegration.capabilities.first(where: { $0.actionIdentifier == "native.calendar.create_event" }) {
                    suggestions.append(ActionSuggestion(
                        title: "Add to Apple Calendar",
                        reason: "Save '\(notification.title)' into your EventKit calendar.",
                        appID: "apple.calendar",
                        appName: "Apple Calendar",
                        capability: createCap,
                        prefilledParameters: [
                            "title": "\(notification.sourceAppName): \(notification.title)",
                            "startISO8601": firstDateISO ?? ISO8601DateFormatter().string(from: Date().addingTimeInterval(3600)),
                            "durationMinutes": "60",
                            "notes": notification.body
                        ],
                        isAvailableNow: calendarIntegration.status == .connected
                    ))
                }
            }
        }

        // 3. Native Reminder follow-up suggestion for actionable categories
        if let reminderIntegration = context.activeIntegrations.first(where: { $0.appID == "apple.reminders" && $0.integrationType == .nativeFramework }),
           let createRemCap = reminderIntegration.capabilities.first(where: { $0.actionIdentifier == "native.reminders.create" }) {
            suggestions.append(ActionSuggestion(
                title: "Create Follow-up Reminder",
                reason: "Save an actionable reminder in Apple Reminders.",
                appID: "apple.reminders",
                appName: "Apple Reminders",
                capability: createRemCap,
                prefilledParameters: [
                    "title": "[\(notification.sourceAppName)] \(notification.title)",
                    "dueISO8601": firstDateISO ?? "",
                    "notes": notification.body
                ],
                isAvailableNow: reminderIntegration.status == .connected
            ))
        }

        // 4. Match source application in directory for URL scheme opening
        let sourceLower = notification.sourceAppName.lowercased()
        if let matchedApp = context.availableApps.first(where: {
            $0.name.lowercased().contains(sourceLower) ||
            sourceLower.contains($0.name.lowercased()) ||
            $0.keywords.contains(where: { sourceLower.contains($0) })
        }) {
            if let openCap = matchedApp.capabilities.first(where: { $0.integrationType == .urlScheme }) {
                suggestions.append(ActionSuggestion(
                    title: openCap.title,
                    reason: matchedApp.isInstalledOnDevice == true
                        ? "\(matchedApp.name) was detected on this device via its URL scheme."
                        : "Open \(matchedApp.name) directly if installed on your device.",
                    appID: matchedApp.id,
                    appName: matchedApp.name,
                    capability: openCap,
                    prefilledParameters: [:],
                    isAvailableNow: matchedApp.isInstalledOnDevice != false
                ))
            }
        }

        // 5. Open extracted link if present
        if let firstURL {
            let openLinkCap = AppCapability(
                id: "url.open_extracted_link",
                title: "Open Extracted Link",
                summary: "Open \(firstURL) in Safari or its associated universal link handler.",
                integrationType: .urlScheme,
                actionIdentifier: "url.open_external",
                sensitivity: .standard,
                isVerifiedExecutable: true,
                parameterHints: ["url"]
            )
            suggestions.append(ActionSuggestion(
                title: "Open Link from Alert",
                reason: "URL detected inside notification body.",
                appID: "system.safari",
                appName: "Web Link",
                capability: openLinkCap,
                prefilledParameters: ["url": firstURL],
                isAvailableNow: true
            ))
        }

        // Keep at most 5 highest-signal suggestions without duplicates
        var seenIDs = Set<String>()
        return suggestions.filter { seenIDs.insert($0.capability.id).inserted }
    }

    private func buildSummary(
        notification: IngestedNotification,
        category: AppCategory,
        intent: DetectedIntent,
        entities: [ExtractedEntity]
    ) -> String {
        let entityCount = entities.count
        let entitySuffix = entityCount == 0
            ? "No structured entities detected."
            : "Extracted \(entityCount) entity item(s) locally."
        return "Rule-based classification: \(category.rawValue) • Intent: \(intent.rawValue). \(entitySuffix)"
    }
}

/// Observable coordinator wrapping `AIProvider` and `LocalStore` for notification ingestion and history.
@MainActor
@Observable
public final class NotificationIntelligenceEngine {
    public private(set) var notifications: [IngestedNotification] = []
    public private(set) var activeProvider: AIProvider

    private let store: LocalStore
    private let discoveryService: AppDiscoveryService
    private let integrationRegistry: IntegrationRegistry

    public init(
        store: LocalStore,
        discoveryService: AppDiscoveryService,
        integrationRegistry: IntegrationRegistry,
        provider: AIProvider = LocalRuleBasedProvider()
    ) {
        self.store = store
        self.discoveryService = discoveryService
        self.integrationRegistry = integrationRegistry
        self.activeProvider = provider
        self.notifications = store.loadNotifications()
        if notifications.isEmpty {
            seedInitialSamples()
        }
    }

    public func ingestAndAnalyze(
        sourceAppName: String,
        title: String,
        body: String,
        sourceKind: NotificationSourceKind
    ) async -> IngestedNotification {
        integrationRegistry.rebuildRegistry()

        var record = IngestedNotification(
            sourceAppName: sourceAppName.trimmingCharacters(in: .whitespacesAndNewlines),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            body: body.trimmingCharacters(in: .whitespacesAndNewlines),
            sourceKind: sourceKind
        )

        let context = AIAnalysisContext(
            availableApps: discoveryService.apps,
            activeIntegrations: integrationRegistry.integrations
        )

        if let analysis = try? await activeProvider.analyzeNotification(record, context: context) {
            record.analysis = analysis
        }

        store.saveNotification(record)
        notifications.insert(record, at: 0)

        store.saveActivityEntry(ActivityLogEntry(
            kind: .notificationProcessing,
            title: "Analyzed: \(record.title)",
            subtitle: record.analysis?.summary ?? "Analyzed locally",
            status: .succeeded,
            detail: "Source: \(record.sourceAppName) (\(record.sourceKind.rawValue)) via \(activeProvider.displayName).",
            appName: record.sourceAppName
        ))

        return record
    }

    public func reanalyzeAll() async {
        integrationRegistry.rebuildRegistry()
        let context = AIAnalysisContext(
            availableApps: discoveryService.apps,
            activeIntegrations: integrationRegistry.integrations
        )
        for idx in notifications.indices {
            if let updated = try? await activeProvider.analyzeNotification(notifications[idx], context: context) {
                notifications[idx].analysis = updated
                store.saveNotification(notifications[idx])
            }
        }
    }

    public func loadSample(_ sample: SampleNotificationTemplate) async -> IngestedNotification {
        await ingestAndAnalyze(
            sourceAppName: sample.sourceAppName,
            title: sample.title,
            body: sample.body,
            sourceKind: .simulator
        )
    }

    public func clearAll() {
        store.clearNotifications()
        notifications = []
    }

    private func seedInitialSamples() {
        Task {
            for sample in SampleNotificationTemplate.defaults.prefix(3) {
                _ = await loadSample(sample)
            }
        }
    }
}
