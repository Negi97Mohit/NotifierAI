import SwiftUI

public struct SettingsView: View {
    @Bindable var container: AppContainer
    @State private var showingResetAlert = false
    @State private var showingOnboarding = false

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            List {
                Section("Permissions & Services") {
                    NavigationLink {
                        PermissionsSettingsView(container: container)
                    } label: {
                        Label("iOS Permissions", systemImage: "hand.raised")
                    }

                    NavigationLink {
                        NativeWorkspaceView(container: container)
                    } label: {
                        Label("Apple Services Workspace", systemImage: "iphone")
                    }

                    Button {
                        showingOnboarding = true
                    } label: {
                        Label("Setup & Permissions Guide", systemImage: "sparkles.rectangle.stack")
                    }
                }

                Section("Intelligence") {
                    HStack {
                        Label("Engine", systemImage: "cpu")
                        Spacer()
                        StatusPill(title: "On-Device", color: .green)
                    }

                    NavigationLink {
                        ClaudeConfigurationView(container: container)
                    } label: {
                        HStack {
                            Label("AI Keychain", systemImage: "key")
                            Spacer()
                            Text(container.claudeConfig.hasStoredKey ? "Saved" : "Optional")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Overview") {
                    LabeledContent("MCP Servers", value: "\(container.mcpClient.servers.count)")
                    LabeledContent("Active Integrations", value: "\(container.integrationRegistry.integrations.count)")
                    LabeledContent("Registered Apps", value: "\(container.discoveryService.apps.filter(\.isUserRegistered).count)")
                }

                Section("Local Data") {
                    Button("Clear Analyzed Alerts") {
                        container.intelligenceEngine.clearAll()
                    }
                    Button("Clear Activity History") {
                        container.actionEngine.clearActivityLog()
                    }
                    Button("Reset All Local Data", role: .destructive) {
                        showingResetAlert = true
                    }
                }

                Section("Diagnostics") {
                    NavigationLink {
                        ArchitectureDiagnosticsView(container: container)
                    } label: {
                        Label("Capabilities & iOS Rules", systemImage: "stethoscope")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
            .navigationTitle("Settings")
            .fullScreenCover(isPresented: $showingOnboarding) {
                OnboardingView(container: container, isReplay: true) {
                    showingOnboarding = false
                }
            }
            .alert("Reset Local Data?", isPresented: $showingResetAlert) {
                Button("Reset", role: .destructive) {
                    container.store.clearAllUserData()
                    container.discoveryService.reloadCatalog()
                    container.integrationRegistry.rebuildRegistry()
                    container.actionEngine.refreshActivityLog()
                    container.workflowEngine.loadSavedWorkflows()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This clears locally stored alerts, activity logs, custom apps, workflows, and server configurations. Keychain secrets are preserved unless removed individually.")
            }
        }
    }
}
