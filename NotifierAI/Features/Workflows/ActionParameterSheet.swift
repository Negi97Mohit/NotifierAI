import SwiftUI

/// Unified interactive execution sheet for inspecting/editing parameters, confirming sensitive actions,
/// viewing structured response cards, and chaining contextual follow-up actions.
public struct ActionParameterSheet: View {
    public let container: AppContainer
    public let initialRequest: ActionRequest
    @Environment(\.dismiss) private var dismiss

    @State private var activeRequest: ActionRequest
    @State private var editableParameters: [String: String]
    @State private var isExecuting = false
    @State private var executionResult: ActionExecutionResult?

    public init(container: AppContainer, request: ActionRequest) {
        self.container = container
        self.initialRequest = request
        self._activeRequest = State(initialValue: request)
        var seeded = request.parameters
        for hint in request.capability.parameterHints where seeded[hint] == nil {
            seeded[hint] = ""
        }
        self._editableParameters = State(initialValue: seeded)
    }

    private var orderedKeys: [String] {
        var keys = activeRequest.capability.parameterHints
        for key in editableParameters.keys.sorted() where !keys.contains(key) {
            keys.append(key)
        }
        return keys
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        AppSymbolBadge(systemImage: activeRequest.capability.integrationType.systemImage, tint: .accentColor, size: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(activeRequest.capability.title)
                                .font(.headline)
                            Text("\(activeRequest.appName) • \(activeRequest.capability.integrationType.rawValue)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)

                    Text(activeRequest.capability.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    HStack {
                        Text("Sensitivity")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        StatusPill(
                            title: activeRequest.capability.sensitivity.rawValue,
                            color: activeRequest.capability.sensitivity == .sensitive ? .red : (activeRequest.capability.sensitivity == .standard ? .orange : .green)
                        )
                    }
                }

                if !orderedKeys.isEmpty {
                    Section("Parameters") {
                        ForEach(orderedKeys, id: \.self) { key in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(key)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                TextField("Enter \(key)", text: Binding(
                                    get: { editableParameters[key] ?? "" },
                                    set: { editableParameters[key] = $0 }
                                ))
                                .textFieldStyle(.roundedBorder)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section {
                    Button {
                        Task { await runCurrentRequest() }
                    } label: {
                        HStack {
                            Spacer()
                            if isExecuting {
                                ProgressView()
                                    .padding(.trailing, 6)
                            }
                            Label(
                                isExecuting ? "Executing..." : (activeRequest.capability.sensitivity == .readOnly ? "Run Action" : "Approve & Execute"),
                                systemImage: "play.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isExecuting)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                }

                if let executionResult {
                    Section("Response") {
                        StructuredResponseView(
                            result: executionResult,
                            container: container,
                            onTriggerFollowUp: { followUp in
                                chainFollowUp(followUp)
                            }
                        )
                        .padding(.vertical, 4)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Run Action")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private func runCurrentRequest() async {
        isExecuting = true
        defer { isExecuting = false }

        let cleaned = editableParameters.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let req = ActionRequest(
            appID: activeRequest.appID,
            appName: activeRequest.appName,
            capability: activeRequest.capability,
            parameters: cleaned,
            sourceDescription: activeRequest.sourceDescription
        )
        executionResult = await container.actionEngine.execute(req)
    }

    private func chainFollowUp(_ followUp: ActionFollowUp) {
        let nextReq = ActionRequest(
            appID: followUp.appID,
            appName: followUp.appName,
            capability: followUp.capability,
            parameters: followUp.parameters,
            sourceDescription: "Follow-Up Action"
        )
        activeRequest = nextReq
        var nextParams = followUp.parameters
        for hint in followUp.capability.parameterHints where nextParams[hint] == nil {
            nextParams[hint] = ""
        }
        editableParameters = nextParams
        executionResult = nil
    }
}
