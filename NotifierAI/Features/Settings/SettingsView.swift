import SwiftUI

public struct SettingsView: View {
    @Bindable var container: AppContainer
    @State private var showingResetAlert = false

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            List {
                Section("AI & Intelligence") {
                    HStack {
                        Label("Active Provider", systemImage: "cpu")
                        Spacer()
                        StatusPill(title: container.intelligenceEngine.activeProvider.displayName, color: .green)
                    }

                    NavigationLink {
                        ClaudeConfigurationView(container: container)
                    } label: {
                        HStack {
                            Label("Claude Configuration", systemImage: "sparkles")
                            Spacer()
                            Text(container.claudeConfig.connectionStatus.label)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Label("On-Device Model Provider", systemImage: "brain")
                        Spacer()
                        Text("Planned")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Privacy & Permissions") {
                    NavigationLink {
                        PermissionsSettingsView(container: container)
                    } label: {
                        Label("iOS Permissions (EventKit, Contacts)", systemImage: "hand.raised")
                    }

                    NavigationLink {
                        NativeWorkspaceView(container: container)
                    } label: {
                        Label("Apple Services Workspace", systemImage: "iphone")
                    }
                }

                Section("Connected Services") {
                    LabeledContent("MCP Servers", value: "\(container.mcpClient.servers.count)")
                    LabeledContent("Registry Bindings", value: "\(container.integrationRegistry.integrations.count)")
                    LabeledContent("Manual Apps", value: "\(container.discoveryService.apps.filter(\.isUserRegistered).count)")
                }

                Section("Local Data Management") {
                    Button("Clear Processed Notifications") {
                        container.intelligenceEngine.clearAll()
                    }
                    Button("Clear Activity History") {
                        container.actionEngine.clearActivityLog()
                    }
                    Button("Reset All Local Data", role: .destructive) {
                        showingResetAlert = true
                    }
                }

                Section("Diagnostics & Platform Boundaries") {
                    NavigationLink {
                        ArchitectureDiagnosticsView(container: container)
                    } label: {
                        Label("System Capabilities & Limitations", systemImage: "stethoscope")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
            .navigationTitle("Settings")
            .alert("Reset Local Data?", isPresented: $showingResetAlert) {
                Button("Reset", role: .destructive) {
                    container.store.clearAllUserData()
                    container.discoveryService.reloadCatalog()
                    container.integrationRegistry.rebuildRegistry()
                    container.actionEngine.refreshActivityLog()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This clears locally stored notifications, activity logs, custom apps, and saved server configurations. Keychain secrets are preserved unless deleted individually.")
            }
        }
    }
}
