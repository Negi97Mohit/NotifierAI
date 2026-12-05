# NotifierAI Architecture

NotifierAI separates UI, discovery, integration registry, MCP transport, native frameworks, notification intelligence, action execution, security, and local persistence into focused modules.

## Layer Breakdown

```
┌────────────────────────────────────────────────────────────────────┐
│                        SwiftUI Views (5 Tabs)                      │
│  HomeView │ AppDirectoryView │ MCPConnectionsView │ Activity │ Set │
└─────┬──────────────┬─────────────────┬──────────────────┬──────────┘
      │              │                 │                  │
      ▼              ▼                 ▼                  ▼
┌────────────────────────────────────────────────────────────────────┐
│                       AppContainer (@Observable)                   │
└──┬──────────┬─────────────┬────────────────┬──────────────┬────────┘
   │          │             │                │              │
   ▼          ▼             ▼                ▼              ▼
Discovery  Integration    MCPClient      AIProvider      ActionEngine
Service     Registry      Service      (LocalRuleBased   (8-Step
                                        / Claude Stub)    Pipeline)
   │          │             │                │              │
   ▼          ▼             ▼                ▼              ▼
Manifest   SwiftData     Keychain      NaturalLanguage   EventKit /
JSON +     LocalStore    Store         + NSDataDetector  Contacts /
canOpenURL                                               Shortcuts /
                                                         MCP / URL
```

## Module Responsibilities

| Module | Path | Responsibility |
| :--- | :--- | :--- |
| **Models** | `NotifierAI/Core/Models/` | `AppProfile`, `AppCapability`, `RegisteredIntegration`, `MCPServerConfig`, `IngestedNotification`, `ActionRequest`, `ActivityLogEntry` |
| **Persistence** | `NotifierAI/Core/Persistence/` | SwiftData `@Model` records (`StoredAppProfile`, `StoredMCPServer`, `StoredNotification`, `StoredActivityEntry`, `StoredIntegration`) wrapped by `LocalStore` |
| **Security** | `NotifierAI/Core/Security/` | `KeychainStore` wrapping `SecItem*` APIs for MCP Bearer/API-key secrets and optional Claude API keys |
| **Discovery** | `NotifierAI/Services/Discovery/` | `AppDiscoveryService` combining `DefaultAppManifests.json`, `UIApplication.canOpenURL`, and manual user registrations |
| **Registry** | `NotifierAI/Services/Registry/` | `IntegrationRegistry` supporting multiple services per app across MCP, Native Frameworks, URL Schemes, Shortcuts, REST APIs, and Manual |
| **MCP Client** | `NotifierAI/Services/MCP/` | `StreamableHTTPTransport` + `LocalDemoMCPTransport` + `MCPClientService` |
| **Native Services** | `NotifierAI/Services/Native/` | `PermissionManager`, `CalendarService`, `RemindersService`, `ContactsService`, `ShortcutsService` |
| **Intelligence** | `NotifierAI/Services/Intelligence/` | `NotificationIntelligenceEngine` + `DeterministicNotificationAnalyzer` + `SampleNotificationTemplate` |
| **AI Abstraction** | `NotifierAI/Services/AI/` | `AIProvider` protocol, `LocalRuleBasedProvider`, `ClaudeProvider` (Phase 2), `FutureLocalModelProvider`, `ClaudeConfigService` |
| **Action Engine** | `NotifierAI/Services/Actions/` | `ActionEngine` enforcing capability verification, permission checks, confirmation dialogs, and activity logging |
| **Notifications & Intents** | `NotifierAI/Services/Notifications/` | `NotificationManager` (`UNUserNotificationCenter`) and `NotifierAppIntents` (`AppIntents` / `AppShortcutsProvider`) |
