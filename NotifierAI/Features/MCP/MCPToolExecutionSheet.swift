import SwiftUI

public struct MCPToolExecutionSheet: View {
    @Bindable var container: AppContainer
    let server: MCPServerConfig
    let tool: MCPToolDefinition
    @Environment(\.dismiss) private var dismiss

    @State private var parameterValues: [String: String] = [:]
    @State private var showingApprovalDialog = false
    @State private var isExecuting = false
    @State private var executionResult: ActionExecutionResult?
    @State private var chainedRequest: ActionRequest?

    public init(container: AppContainer, server: MCPServerConfig, tool: MCPToolDefinition) {
        self.container = container
        self.server = server
        self.tool = tool
    }

    private var schemaProps: [MCPSchemaProperty] {
        tool.schemaProperties
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Tool Specification") {
                    LabeledContent("Tool Name", value: tool.name)
                    if let desc = tool.description {
                        Text(desc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Input Arguments") {
                    if schemaProps.isEmpty {
                        Text("This tool takes no required input parameters.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(schemaProps) { prop in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(prop.name)
                                        .font(.subheadline.weight(.medium))
                                    if prop.isRequired {
                                        Text("Required")
                                            .font(.caption2)
                                            .foregroundStyle(.red)
                                    }
                                    Spacer()
                                    Text(prop.type)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                if !prop.enumValues.isEmpty {
                                    Picker(prop.name, selection: Binding(
                                        get: { parameterValues[prop.name] ?? prop.enumValues.first ?? "" },
                                        set: { parameterValues[prop.name] = $0 }
                                    )) {
                                        ForEach(prop.enumValues, id: \.self) { option in
                                            Text(option).tag(option)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                } else if prop.type.lowercased() == "boolean" {
                                    Toggle(prop.description.isEmpty ? prop.name : prop.description, isOn: Binding(
                                        get: { (parameterValues[prop.name] ?? "false").lowercased() == "true" },
                                        set: { parameterValues[prop.name] = $0 ? "true" : "false" }
                                    ))
                                    .font(.caption)
                                } else {
                                    TextField(prop.description.isEmpty ? "Enter \(prop.name)" : prop.description, text: Binding(
                                        get: { parameterValues[prop.name] ?? "" },
                                        set: { parameterValues[prop.name] = $0 }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .keyboardType(prop.type.lowercased() == "integer" ? .numberPad : (prop.type.lowercased() == "number" ? .decimalPad : .default))
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if let executionResult {
                    Section("Execution Result") {
                        StructuredResponseView(
                            result: executionResult,
                            container: container,
                            onTriggerFollowUp: { followUp in
                                chainedRequest = ActionRequest(
                                    appID: followUp.appID,
                                    appName: followUp.appName,
                                    capability: followUp.capability,
                                    parameters: followUp.parameters,
                                    sourceDescription: "MCP Follow-Up"
                                )
                            }
                        )
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Execute MCP Tool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isExecuting ? "Running..." : "Execute") {
                        showingApprovalDialog = true
                    }
                    .disabled(isExecuting)
                }
            }
            .confirmationDialog(
                "Approve MCP Tool Call",
                isPresented: $showingApprovalDialog,
                titleVisibility: .visible
            ) {
                Button("Approve & Run '\(tool.name)'") {
                    Task {
                        await executeToolViaActionEngine()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Send tools/call for '\(tool.name)' to \(server.name)?")
            }
            .sheet(item: $chainedRequest) { req in
                ActionParameterSheet(container: container, request: req)
            }
        }
    }

    private func executeToolViaActionEngine() async {
        isExecuting = true
        defer { isExecuting = false }

        let capability = AppCapability(
            id: "mcp.\(server.id.uuidString).\(tool.name)",
            title: tool.title ?? tool.name,
            summary: tool.description ?? "MCP Tool",
            integrationType: .mcp,
            actionIdentifier: "mcp.tool.\(server.id.uuidString).\(tool.name)",
            sensitivity: .standard,
            isVerifiedExecutable: true
        )

        var merged = parameterValues
        for prop in schemaProps where !prop.enumValues.isEmpty && merged[prop.name] == nil {
            merged[prop.name] = prop.enumValues.first
        }
        let cleanParams = merged.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let request = ActionRequest(
            appID: server.linkedAppID ?? "notifierai.demo_mcp_hub",
            appName: server.name,
            capability: capability,
            parameters: cleanParams,
            sourceDescription: "MCP Tool Inspector"
        )

        executionResult = await container.actionEngine.execute(request)
    }
}
