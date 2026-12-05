import SwiftUI

public struct ArchitectureDiagnosticsView: View {
    @Bindable var container: AppContainer

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        List {
            Section("Implemented (Live on iOS)") {
                diagnosticRow("Permitted App Discovery", detail: "UIApplication.canOpenURL across \(container.discoveryService.declaredQuerySchemes.count)/50 Info.plist schemes, Apple App Store iTunes lookup, on-demand scheme probing, and manual registration.")
                diagnosticRow("Native Apple Integrations", detail: "EventKit Calendar & Reminders, Contacts search, Shortcuts URL bridge, and AppIntents.")
                diagnosticRow("MCP Client (Streamable HTTP)", detail: "JSON-RPC 2.0 initialize, notifications/initialized, tools/list, tools/call with schema-typed arguments, SSE + Mcp-Session-Id + Keychain auth.")
                diagnosticRow("Authenticated REST APIs", detail: "GET/POST/PUT/PATCH/DELETE endpoints with Keychain Bearer/API-Key auth, {{param}} templating, and structured JSON response cards.")
                diagnosticRow("Multi-Step Workflow Engine", detail: "Contextual and custom multi-step plans with step toggling, {{prev.output}} chaining, inline approval gates, and interactive response cards.")
                diagnosticRow("Local Notification Intelligence", detail: "NaturalLanguage NLTagger, NSDataDetector dates/links, currency/flight/tracking regex, rule-based routing.")
                diagnosticRow("Unified Action Engine", detail: "Capability checks, permission checks, user confirmation for sensitive actions, and SwiftData activity logs.")
            }

            Section("Simulated / Demonstration") {
                diagnosticRow("Notification Ingestion Studio", detail: "Because iOS sandboxes notifications per app, third-party alerts are simulated or pasted locally.")
                diagnosticRow("Built-in Demo MCP Server", detail: "In-process JSON-RPC 2.0 server with 4 deterministic tools for testing without external infrastructure.")
            }

            Section("Future (Phase 2)") {
                diagnosticRow("ClaudeProvider", detail: "Anthropic Messages API + dynamic MCP tool orchestration once an API key is configured.")
                diagnosticRow("UNNotificationServiceExtension", detail: "Extension target for enriching NotifierAI's own forwarded/webhook push notifications.")
                diagnosticRow("On-Device Model Provider", detail: "Future local LLM backend implementing the AIProvider protocol.")
            }

            Section("Declared LSApplicationQueriesSchemes (\(container.discoveryService.declaredQuerySchemes.count))") {
                Text(container.discoveryService.declaredQuerySchemes.joined(separator: ", "))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func diagnosticRow(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.subheadline.weight(.medium))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
