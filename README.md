# NotifierAI — Native iOS Application

NotifierAI is a native SwiftUI iOS application designed to help users discover installed and supported applications within iOS sandbox boundaries, connect external services via the **Model Context Protocol (MCP)**, integrate native Apple frameworks (**EventKit Calendar & Reminders**, **Contacts**, **Shortcuts**, **App Intents**), classify notifications locally without an API key, and execute verified actions through a unified **Action Engine**.

> **Zero-API-Key Phase 1:** NotifierAI works completely without a Claude API key, paid AI APIs, or external LLMs. Claude integration is isolated behind an `AIProvider` protocol for Phase 2.

---

## Key Features Implemented

1. **Permitted Application Discovery & App Directory**
   - Uses `UIApplication.shared.canOpenURL(_:)` strictly within Apple's `Info.plist` `LSApplicationQueriesSchemes` limit (33 declared schemes, under Apple's 50-scheme cap).
   - Native framework checks for EventKit (Calendar, Reminders) and Contacts.
   - Data-driven `DefaultAppManifests.json` spanning all 11 categories (`Communication`, `Finance`, `Shopping`, `Food and Delivery`, `Travel`, `Productivity`, `Social Media`, `Entertainment`, `Utilities`, `Health and Fitness`, `Other`).
   - Full manual app registration and multi-service per-app integration attachment persisted in SwiftData.

2. **MCP Integration Centre**
   - Standards-compliant **Streamable HTTP** (`2025-03-26`) MCP client supporting `initialize`, `notifications/initialized`, `tools/list` (paginated), `tools/call`, `Mcp-Session-Id`, JSON and SSE (`text/event-stream`) responses, and Bearer / custom-header authentication stored in **iOS Keychain**.
   - Built-in **Local Demo MCP Server** (`LocalDemoMCPTransport`) so users can connect, inspect JSON input schemas, toggle individual tools, and execute tools immediately offline.
   - Companion Node.js HTTP test server in `tools/mock-mcp-server/` for testing real network MCP calls.

3. **Native Apple Integrations**
   - **Calendar (`EventKit`)**: Read upcoming events, detect scheduling conflicts, create events.
   - **Reminders (`EventKit`)**: Read incomplete reminders, create reminders, mark reminders complete.
   - **Contacts (`CNContactStore`)**: On-demand contact lookup.
   - **App Intents & Shortcuts**: Exposes NotifierAI actions (`CheckUpcomingScheduleIntent`, `CreateNotifierReminderIntent`, `OpenNotifierSimulatorIntent`) via `AppShortcutsProvider` and launches Apple Shortcuts via `shortcuts://`.

4. **Local Notification Intelligence Engine (No LLM Required)**
   - Uses Apple `NaturalLanguage` (`NLTagger`), `NSDataDetector` (dates & URLs), currency/flight/tracking regex extractors, and deterministic keyword scoring.
   - Suggests contextual actions backed by connected MCP tools, native EventKit capabilities, or URL scheme fallbacks.
   - Includes an interactive **Notification Simulator** with 7 realistic presets.

5. **Unified Action Engine & Activity Audit Log**
   - 8-step pipeline: receive → identify → capability verification → permission/auth check → user confirmation for non-read-only actions → execute → verify → log to SwiftData.
   - Never simulates success for unconnected capabilities; clearly explains unavailability and offers URL fallback where possible.

---

## Documentation Index

- [Architecture Overview](docs/ARCHITECTURE.md)
- [MCP Integration Guide](docs/MCP_INTEGRATION_GUIDE.md)
- [Application Capability Manifests](docs/CAPABILITY_MANIFESTS.md)
- [Known iOS Platform Limitations](docs/IOS_LIMITATIONS.md)
- [Build Instructions (macOS / Xcode)](docs/BUILD_INSTRUCTIONS.md)
- [Claude Phase 2 Integration Roadmap](docs/CLAUDE_INTEGRATION_ROADMAP.md)
