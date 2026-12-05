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
                PlatformNoticeBanner(
                    title: "Claude Is Optional (Phase 2)",
                    message: "NotifierAI works without a Claude API key. Phase 1 uses the local rule-based engine, EventKit, and MCP tools directly. Save a key here only when preparing for Phase 2.",
                    systemImage: "sparkles"
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section("Status") {
                HStack {
                    Text("Claude Status")
                    Spacer()
                    StatusPill(
                        title: container.claudeConfig.connectionStatus.label,
                        color: container.claudeConfig.hasStoredKey ? .blue : .secondary
                    )
                }
                LabeledContent("Active Phase 1 Engine", value: container.intelligenceEngine.activeProvider.displayName)
            }

            Section("API Key (iOS Keychain)") {
                SecureField("sk-ant-... (Optional)", text: $apiKeyInput)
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

            Section("Model Selection (Phase 2 Placeholder)") {
                Picker("Preferred Model", selection: selectedModelBinding) {
                    ForEach(ClaudeModelOption.allCases) { model in
                        Text(model.displayName).tag(model)
                    }
                }
            }

            Section("Test Configuration") {
                Button("Verify Local Configuration") {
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

            Section("Planned Phase 2 Capabilities") {
                Text("When enabled in a future release, ClaudeProvider will handle natural-language notification summarization, multi-step workflow planning, and autonomous MCP tool selection using the exact same ActionEngine and IntegrationRegistry built in Phase 1.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Claude Configuration")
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
