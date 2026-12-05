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
                    if container.mcpClient.servers.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                AppSymbolBadge(systemImage: "network", tint: .blue, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("No MCP Servers Connected")
                                        .font(.subheadline.weight(.semibold))
                                    Text("Add a Streamable HTTP MCP endpoint to discover tools and connect external apps.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Button {
                                showingAddServer = true
                            } label: {
                                Label("Add MCP Server", systemImage: "plus")
                                    .font(.subheadline.weight(.medium))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 4)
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
                } header: {
                    Text("MCP Servers (\(container.mcpClient.servers.count))")
                } footer: {
                    Text("Credentials are stored in iOS Keychain. Tool calls require explicit approval.")
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
            .navigationTitle("MCP")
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
                systemImage: "server.rack",
                tint: state.isConnected ? .green : .blue
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(server.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(state.isConnected ? "\(enabledTools)/\(totalTools) tools active" : server.serverURL)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            StatusPill(title: state.label, color: statusColor)
        }
        .padding(.vertical, 2)
    }
}
