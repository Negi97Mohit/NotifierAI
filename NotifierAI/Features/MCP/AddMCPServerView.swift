import SwiftUI

public struct AddMCPServerView: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var serverURL = "https://"
    @State private var transportType: MCPTransportType = .streamableHTTP
    @State private var authType: MCPAuthType = .none
    @State private var authHeaderName = "X-API-Key"
    @State private var secretCredential = ""
    @State private var linkedAppID: String = ""
    @State private var isAutoConnect = false
    @State private var connectImmediately = true
    @State private var errorMessage: String?

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Server Endpoint") {
                    TextField("Server Name (e.g. Linear MCP)", text: $name)
                    Picker("Transport", selection: $transportType) {
                        ForEach(MCPTransportType.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    if transportType == .streamableHTTP {
                        TextField("MCP Endpoint URL (e.g. http://localhost:8787/mcp)", text: $serverURL)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                }

                if transportType == .streamableHTTP {
                    Section("Authentication (Stored in iOS Keychain)") {
                        Picker("Auth Method", selection: $authType) {
                            ForEach(MCPAuthType.allCases) { a in
                                Text(a.rawValue).tag(a)
                            }
                        }
                        if authType == .customHeader {
                            TextField("Header Name", text: $authHeaderName)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                        if authType != .none {
                            SecureField(authType == .bearerToken ? "Bearer Token" : "API Key", text: $secretCredential)
                        }
                    }
                }

                Section("App Directory Link (Optional)") {
                    Picker("Associated App", selection: $linkedAppID) {
                        Text("None (Standalone MCP Service)").tag("")
                        ForEach(container.discoveryService.apps) { app in
                            Text(app.name).tag(app.id)
                        }
                    }
                    Toggle("Auto-connect on launch", isOn: $isAutoConnect)
                    Toggle("Connect and discover tools now", isOn: $connectImmediately)
                }

                if let errorMessage {
                    Section("Error") {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add MCP Server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await saveServer()
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveServer() async {
        do {
            let finalURL = transportType == .localDemo ? "local://demo.notifierai.mcp" : serverURL
            let created = try container.mcpClient.addServer(
                name: name,
                serverURL: finalURL,
                transportType: transportType,
                authType: authType,
                authHeaderName: authHeaderName,
                secretCredential: secretCredential,
                linkedAppID: linkedAppID.isEmpty ? nil : linkedAppID,
                isAutoConnect: isAutoConnect
            )
            if connectImmediately {
                try await container.mcpClient.connect(serverID: created.id)
                container.actionEngine.logCustomActivity(
                    kind: .connectionEvent,
                    title: "Connected MCP: \(created.name)",
                    subtitle: "Discovered \(container.mcpClient.discoveredTools[created.id]?.count ?? 0) tool(s)",
                    status: .succeeded,
                    detail: "Endpoint: \(created.serverURL)",
                    appName: created.name
                )
            }
            container.integrationRegistry.rebuildRegistry()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            container.integrationRegistry.rebuildRegistry()
        }
    }
}
