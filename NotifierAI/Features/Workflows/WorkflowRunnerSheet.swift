import SwiftUI

/// Interactive multi-step task runner allowing step toggling, parameter inspection,
/// inline approval gates for sensitive actions, and rich per-step structured responses.
public struct WorkflowRunnerSheet: View {
    @Bindable var container: AppContainer
    public let plan: WorkflowPlan
    @Environment(\.dismiss) private var dismiss

    @State private var savedConfirmation = false

    public init(container: AppContainer, plan: WorkflowPlan) {
        self.container = container
        self.plan = plan
    }

    private var engine: WorkflowEngine { container.workflowEngine }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            AppSymbolBadge(systemImage: plan.iconSymbol, tint: .accentColor, size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plan.title)
                                    .font(.headline)
                                Text(plan.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                if let approvalIdx = engine.awaitingApprovalIndex,
                   engine.stepStates.indices.contains(approvalIdx) {
                    let pendingStep = engine.stepStates[approvalIdx].step
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Approval Required for Step \(approvalIdx + 1)", systemImage: "hand.raised.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.orange)
                            Text("Execute '\(pendingStep.title)' on \(pendingStep.appName) via \(pendingStep.capability.integrationType.rawValue)?")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                Button("Approve & Continue") {
                                    Task { await engine.approveCurrentStep() }
                                }
                                .buttonStyle(.borderedProminent)
                                Button("Skip Step") {
                                    Task { await engine.skipCurrentStep() }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Workflow Steps (\(engine.stepStates.count))") {
                    ForEach(Array(engine.stepStates.enumerated()), id: \.element.id) { index, state in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 10) {
                                stepBadge(index: index, status: state.status)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(state.step.title)
                                            .font(.subheadline.weight(.semibold))
                                        Spacer()
                                        StatusPill(title: state.status.rawValue, color: statusColor(state.status))
                                    }
                                    Text("\(state.step.appName) • \(state.step.capability.integrationType.rawValue)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(state.step.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if !engine.isRunning && state.result == nil {
                                Toggle("Include step", isOn: Binding(
                                    get: { state.step.isEnabled },
                                    set: { engine.updateStepEnabled($0, at: index) }
                                ))
                                .font(.caption)

                                let paramKeys = orderedKeys(for: state.step)
                                if !paramKeys.isEmpty && state.step.isEnabled {
                                    DisclosureGroup("Step Parameters") {
                                        VStack(spacing: 8) {
                                            ForEach(paramKeys, id: \.self) { key in
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(key)
                                                        .font(.caption2.weight(.semibold))
                                                        .foregroundStyle(.secondary)
                                                    TextField(key, text: Binding(
                                                        get: { state.step.parameters[key] ?? "" },
                                                        set: { engine.updateStepParameter(key: key, value: $0, at: index) }
                                                    ))
                                                    .textFieldStyle(.roundedBorder)
                                                    .font(.caption)
                                                }
                                            }
                                        }
                                        .padding(.top, 4)
                                    }
                                    .font(.caption.weight(.medium))
                                }
                            }

                            if let result = state.result {
                                Divider()
                                StructuredResponseView(result: result, container: container)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Workflow Runner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if !plan.isCustomSaved {
                        Button {
                            engine.saveCustomWorkflow(plan)
                            savedConfirmation = true
                        } label: {
                            Image(systemName: savedConfirmation ? "bookmark.fill" : "bookmark")
                        }
                        .accessibilityLabel("Save Workflow")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(engine.isRunning ? "Running..." : "Run") {
                        Task { await engine.startExecution() }
                    }
                    .disabled(engine.isRunning)
                }
            }
            .onAppear {
                if engine.activePlan?.id != plan.id {
                    engine.prepareSession(plan: plan)
                }
            }
        }
    }

    private func orderedKeys(for step: WorkflowStepDefinition) -> [String] {
        var keys = step.capability.parameterHints
        for key in step.parameters.keys.sorted() where !keys.contains(key) {
            keys.append(key)
        }
        return keys
    }

    private func stepBadge(index: Int, status: WorkflowStepRunStatus) -> some View {
        ZStack {
            Circle()
                .fill(statusColor(status).opacity(0.15))
                .frame(width: 26, height: 26)
            if status == .running {
                ProgressView()
                    .controlSize(.mini)
            } else {
                Text("\(index + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(statusColor(status))
            }
        }
    }

    private func statusColor(_ status: WorkflowStepRunStatus) -> Color {
        switch status {
        case .pending: return .secondary
        case .running: return .blue
        case .awaitingApproval: return .orange
        case .succeeded: return .green
        case .failed: return .red
        case .skipped: return .secondary
        }
    }
}

/// Sheet for creating and saving a custom multi-step workflow from any verified integration capability.
public struct CreateWorkflowSheet: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var summary = ""
    @State private var steps: [WorkflowStepDefinition] = []
    @State private var showingCapabilityPicker = false

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Workflow Details") {
                    TextField("Workflow Name (e.g. Morning Triage)", text: $title)
                    TextField("Description", text: $summary)
                }

                Section("Steps (\(steps.count))") {
                    if steps.isEmpty {
                        Text("Add one or more verified actions from your connected apps, MCP servers, REST endpoints, or Apple frameworks.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(steps) { step in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.title)
                                    .font(.subheadline.weight(.medium))
                                Text("\(step.appName) • \(step.capability.integrationType.rawValue)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete { offsets in
                            steps.remove(atOffsets: offsets)
                        }
                    }

                    Button {
                        showingCapabilityPicker = true
                    } label: {
                        Label("Add Action Step", systemImage: "plus.circle.fill")
                    }
                }
            }
            .navigationTitle("New Workflow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let plan = WorkflowPlan(
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? "Custom multi-step workflow (\(steps.count) steps)."
                                : summary.trimmingCharacters(in: .whitespacesAndNewlines),
                            category: .productivity,
                            iconSymbol: "arrow.triangle.branch",
                            steps: steps,
                            isCustomSaved: true
                        )
                        container.workflowEngine.saveCustomWorkflow(plan)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || steps.isEmpty)
                }
            }
            .sheet(isPresented: $showingCapabilityPicker) {
                capabilityPickerSheet
            }
        }
    }

    private var capabilityPickerSheet: some View {
        NavigationStack {
            List {
                let capabilities = container.integrationRegistry.allExecutableCapabilities()
                ForEach(capabilities, id: \.capability.id) { item in
                    Button {
                        var defaultParams: [String: String] = [:]
                        for hint in item.capability.parameterHints {
                            defaultParams[hint] = ""
                        }
                        steps.append(WorkflowStepDefinition(
                            title: item.capability.title,
                            subtitle: item.capability.summary,
                            appID: item.appID,
                            appName: item.appName,
                            capability: item.capability,
                            parameters: defaultParams
                        ))
                        showingCapabilityPicker = false
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.capability.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("\(item.appName) • \(item.capability.integrationType.rawValue)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Choose Step Action")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showingCapabilityPicker = false }
                }
            }
        }
    }
}
