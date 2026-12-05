import SwiftUI

public struct MCPServerDetailView: View {
    @Bindable var container: AppContainer
    let server: MCPServerConfig
    @Environment(\.dismiss) private var dismiss

    @State private var selectedToolForExecution: MCPToolDefinition?
    @State private var statusError: String?
    @State private var isBusy = false

    public init(container: AppContainer, server: MCPServerConfig) {
        self.container = container
        self.server = server
    }

    private var currentServer: MCPServerConfig {
        container.mcpClient.servers.first(where: { $0.id == server.id }) ?? server
    }

    private var state: MCPConnectionState {
        container.mcpClient.connectionStates[server.id] ?? .disconnected
    }

    private var tools: [MCPToolDefinition] {
        container.mcpClient.discoveredTools[server.id] ?? []
    }

    public var body: some View {
        List {
            connectionSection
            toolsSection

            Section {
                Button("Remove MCP Server", role: .destructive) {
                    Task {
                        await container.mcpClient.deleteServer(id: server.id)
                        container.integrationRegistry.rebuildRegistry()
                        dismiss()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
        .navigationTitle(currentServer.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedToolForExecution) { tool in
            MCPToolExecutionSheet(container: container, server: currentServer, tool: tool)
        }
    }

    private var connectionSection: some View {
        Section("Connection") {
            LabeledContent("Transport", value: currentServer.transportType.rawValue)
            LabeledContent("Endpoint", value: currentServer.serverURL)
            LabeledContent("Auth", value: currentServer.authType.rawValue)

            if currentServer.authType != .none {
                LabeledContent(
                    "Keychain Credential",
                    value: container.mcpClient.hasStoredCredential(for: currentServer.id) ? "Stored Securely" : "Missing"
                )
            }

            HStack {
                Text("Status")
                Spacer()
                Text(state.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(state.isConnected ? .green : .secondary)
            }

            if case .connected(let version, let serverTitle) = state {
                LabeledContent("Server Identity", value: serverTitle)
                LabeledContent("Protocol Version", value: version)
            }

            if let instructions = container.mcpClient.serverInstructions[server.id], !instructions.isEmpty {
                Text(instructions)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let statusError {
                Text(statusError)
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if case .failed(let msg) = state {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                if state.isConnected {
                    Button("Refresh Tools") {
                        Task {
                            isBusy = true
                            defer { isBusy = false }
                            do {
                                try await container.mcpClient.refreshTools(serverID: server.id)
                                container.integrationRegistry.rebuildRegistry()
                                statusError = nil
                            } catch {
                                statusError = error.localizedDescription
                            }
                        }
                    }
                    .disabled(isBusy)

                    Spacer()

                    Button("Disconnect", role: .destructive) {
                        Task {
                            await container.mcpClient.disconnect(serverID: server.id)
                            container.integrationRegistry.rebuildRegistry()
                        }
                    }
                    .disabled(isBusy)
                } else {
                    Button(isBusy ? "Connecting..." : "Connect & Discover Tools") {
                        Task {
                            isBusy = true
                            defer { isBusy = false }
                            do {
                                try await container.mcpClient.connect(serverID: server.id)
                                container.integrationRegistry.rebuildRegistry()
                                statusError = nil
                                container.actionEngine.logCustomActivity(
                                    kind: .connectionEvent,
                                    title: "Connected \(currentServer.name)",
                                    subtitle: "Discovered \(container.mcpClient.discoveredTools[server.id]?.count ?? 0) tool(s)",
                                    status: .succeeded,
                                    detail: "Initialized MCP session and retrieved tools/list.",
                                    appName: currentServer.name
                                )
                            } catch {
                                statusError = error.localizedDescription
                                container.actionEngine.logCustomActivity(
                                    kind: .connectionEvent,
                                    title: "Failed MCP Connection",
                                    subtitle: currentServer.name,
                                    status: .failed,
                                    detail: error.localizedDescription,
                                    appName: currentServer.name
                                )
                            }
                        }
                    }
                    .disabled(isBusy)
                }
            }
        }
    }

    private var toolsSection: some View {
        Section("Discovered Tools (\(tools.count))") {
            if tools.isEmpty {
                Text(state.isConnected ? "Server returned no tools." : "Connect to discover available MCP tools and inspect their JSON schemas.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(tools) { tool in
                    let isEnabled = container.mcpClient.isToolEnabled(tool.name, serverID: server.id)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tool.title ?? tool.name)
                                    .font(.subheadline.weight(.semibold))
                                Text(tool.name)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { isEnabled },
                                set: { newValue in
                                    container.mcpClient.setToolEnabled(newValue, toolName: tool.name, serverID: server.id)
                                    container.integrationRegistry.rebuildRegistry()
                                }
                            ))
                            .labelsHidden()
                        }

                        if let desc = tool.description {
                            Text(desc)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        DisclosureGroup("Input Schema") {
                            Text(tool.inputSchema.prettyPrinted())
                                .font(.system(.caption2, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(.top, 4)
                        }
                        .font(.caption)

                        HStack {
                            if tool.annotations?.readOnlyHint == true {
                                StatusPill(title: "Read Only", color: .blue)
                            }
                            if tool.annotations?.destructiveHint == true {
                                StatusPill(title: "Destructive", color: .red)
                            }
                            Spacer()
                            Button("Test & Execute") {
                                selectedToolForExecution = tool
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(!state.isConnected || !isEnabled)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }
}
