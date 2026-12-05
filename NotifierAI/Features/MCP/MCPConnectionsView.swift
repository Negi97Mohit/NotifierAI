import SwiftUI

public struct MCPConnectionsView: View {
    @Bindable var container: AppContainer
    @State private var showingAddServer = false

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    PlatformNoticeBanner(
                        title: "Model Context Protocol (MCP)",
                        message: "MCP is NotifierAI's primary integration protocol—no Claude API key is required. Connect remote Streamable HTTP MCP servers or use the built-in Demo Server to inspect schemas and execute tools with explicit approval.",
                        systemImage: "network"
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section("Configured Servers (\(container.mcpClient.servers.count))") {
                    if container.mcpClient.servers.isEmpty {
                        ContentUnavailableView(
                            "No MCP Servers",
                            systemImage: "server.rack",
                            description: Text("Add a Streamable HTTP MCP server URL to discover and run tools.")
                        )
                    } else {
                        ForEach(container.mcpClient.servers) { server in
                            NavigationLink {
                                MCPServerDetailView(container: container, server: server)
                            } label: {
                                MCPServerRow(
                                    server: server,
                                    state: container.mcpClient.connectionStates[server.id] ?? .disconnected,
                                    totalTools: container.mcpClient.discoveredTools[server.id]?.count ?? 0,
                                    enabledTools: container.mcpClient.enabledToolsCount(for: server.id)
                                )
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
            .navigationTitle("MCP Connections")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAddServer = true
                    } label: {
                        Label("Add Server", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddServer) {
                AddMCPServerView(container: container)
            }
        }
    }
}

private struct MCPServerRow: View {
    let server: MCPServerConfig
    let state: MCPConnectionState
    let totalTools: Int
    let enabledTools: Int

    private var statusColor: Color {
        switch state {
        case .connected: return .green
        case .connecting: return .orange
        case .disconnected: return .secondary
        case .failed: return .red
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            AppSymbolBadge(
                systemImage: server.transportType == .localDemo ? "cpu" : "server.rack",
                tint: state.isConnected ? .green : .blue
            )
            VStack(alignment: .leading, spacing: 3) {
                Text(server.name)
                    .font(.body.weight(.medium))
                Text(server.serverURL)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if state.isConnected {
                    Text("\(enabledTools)/\(totalTools) tools enabled")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            StatusPill(title: state.label, color: statusColor)
        }
        .padding(.vertical, 2)
    }
}
