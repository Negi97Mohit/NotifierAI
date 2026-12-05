# Known iOS Platform Limitations

NotifierAI is built strictly with public, App-Store-compliant Apple frameworks. No private APIs, jailbreak entitlements, or undocumented workarounds are used.

## 1. Installed Application Enumeration
- **Limitation:** iOS does not provide a public API for third-party apps to list all installed applications on the user's iPhone (private APIs such as `LSApplicationWorkspace` cause App Store rejection).
- **Legitimate Alternative Implemented:**
  - `UIApplication.shared.canOpenURL(_:)` for URL schemes explicitly declared in `Info.plist` under `LSApplicationQueriesSchemes`.
  - Apple enforces a hard limit of **50 schemes** in `LSApplicationQueriesSchemes` for apps linked on iOS 15+. NotifierAI declares **33** schemes in `Info.plist`.
  - Users can manually register any application or custom URL scheme in **App Directory → +**.

## 2. Reading Notifications from Other Apps
- **Limitation:** iOS sandboxing prevents any third-party app from reading, intercepting, or subscribing to push or local notifications delivered to other apps. `UNNotificationServiceExtension` only runs for push notifications sent to NotifierAI's *own* bundle identifier.
- **Legitimate Alternative Implemented:**
  - Full `UNUserNotificationCenter` support (categories, foreground handling, actionable responses) for NotifierAI's own alerts.
  - **Notification Simulation & Ingestion Studio** (`NotificationSimulatorSheet`) allowing users to test presets or paste notification text through the full `NaturalLanguage` + `NSDataDetector` + `IntegrationRegistry` pipeline.
  - Future-ready architecture for Apple Shortcuts automations or forwarded webhook pushes delivered to a future `UNNotificationServiceExtension`.

## 3. Running Local Stdio MCP Servers on iOS
- **Limitation:** iOS apps cannot spawn arbitrary child processes (such as `npx` or Python `stdio` MCP servers) inside the iOS sandbox.
- **Legitimate Alternative Implemented:**
  - Standards-compliant **Streamable HTTP** (`2025-03-26`) client for remote or LAN-hosted MCP servers.
  - Built-in in-process **Local Demo MCP Server** (`LocalDemoMCPTransport`) for offline testing on device.

## 4. Apple Permission Prompts
- **Limitation:** iOS displays system permission dialogs for Calendar, Reminders, Contacts, and Notifications **once** per install. If denied, subsequent API requests return `false` without re-prompting.
- **Legitimate Alternative Implemented:**
  - Permissions are requested lazily only when the user invokes the relevant feature, and **Settings → Permissions** provides a direct button to open iOS App Settings.
