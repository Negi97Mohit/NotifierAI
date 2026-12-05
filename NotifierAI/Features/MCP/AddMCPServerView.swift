import SwiftUI

public struct AddMCPServerView: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var serverURL = "https://"
    @State private var authType: MCPAuthType = .none
    @State private var authHeaderName = "X-API-Key"
    @State private var secretCredential = ""
    @State private var linkedAppID: String = ""
    @State private var isAutoConnect = true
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
                    TextField("Streamable HTTP URL (https://...)", text: $serverURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }

                Section("Authentication (iOS Keychain)") {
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
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                }

                Section("App Link (Optional)") {
                    Picker("Associated App", selection: $linkedAppID) {
                        Text("Standalone Service").tag("")
                        ForEach(container.discoveryService.apps) { app in
                            Text(app.name).tag(app.id)
                        }
                    }
                    Toggle("Auto-connect on launch", isOn: $isAutoConnect)
                    Toggle("Connect and discover tools now", isOn: $connectImmediately)
                }

                if let errorMessage {
                    Section("Connection Notice") {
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
                        Task { await saveServer() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveServer() async {
        do {
            let created = try container.mcpClient.addServer(
                name: name,
                serverURL: serverURL,
                transportType: .streamableHTTP,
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
