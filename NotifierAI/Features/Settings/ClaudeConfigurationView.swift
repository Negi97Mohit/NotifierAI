import SwiftUI

public struct ClaudeConfigurationView: View {
    @Bindable var container: AppContainer
    @State private var apiKeyInput = ""
    @State private var testFeedback: String?
    @State private var errorText: String?

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        Form {
            Section {
                Text("NotifierAI runs all classification, entity extraction, workflows, and MCP/REST integrations locally without requiring an external AI key. Store an Anthropic API key here if you want to prepare cloud AI credentials in iOS Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Status") {
                HStack {
                    Text("Credential Status")
                    Spacer()
                    StatusPill(
                        title: container.claudeConfig.hasStoredKey ? "Saved in Keychain" : "Not Set",
                        color: container.claudeConfig.hasStoredKey ? .green : .secondary
                    )
                }
                HStack {
                    Text("Active Engine")
                    Spacer()
                    Text(container.intelligenceEngine.activeProvider.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Section("Anthropic API Key (iOS Keychain)") {
                SecureField("sk-ant-...", text: $apiKeyInput)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                Button("Save Key to Keychain") {
                    do {
                        try container.claudeConfig.saveAPIKey(apiKeyInput)
                        apiKeyInput = ""
                        errorText = nil
                        testFeedback = container.claudeConfig.lastTestMessage
                    } catch {
                        errorText = error.localizedDescription
                    }
                }
                .disabled(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if container.claudeConfig.hasStoredKey {
                    Button("Remove Stored Key", role: .destructive) {
                        do {
                            try container.claudeConfig.removeAPIKey()
                            errorText = nil
                            testFeedback = container.claudeConfig.lastTestMessage
                        } catch {
                            errorText = error.localizedDescription
                        }
                    }
                }
            }

            Section("Preferred Model") {
                Picker("Model", selection: selectedModelBinding) {
                    ForEach(ClaudeModelOption.allCases) { model in
                        Text(model.displayName).tag(model)
                    }
                }
            }

            Section("Validation") {
                Button("Verify Keychain Format") {
                    testFeedback = container.claudeConfig.runConfigurationCheck()
                }
                if let testFeedback {
                    Text(testFeedback)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let errorText {
                    Text(errorText)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("AI Keychain")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
    }

    @MainActor
    private var selectedModelBinding: Binding<ClaudeModelOption> {
        Binding(
            get: { container.claudeConfig.selectedModel },
            set: { container.claudeConfig.selectedModel = $0 }
        )
    }
}
