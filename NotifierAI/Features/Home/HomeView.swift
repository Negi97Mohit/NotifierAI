import SwiftUI

public struct HomeView: View {
    @Bindable var container: AppContainer
    @Binding var selectedTab: PrimaryTab

    @State private var showingSimulator = false
    @State private var showingNativeWorkspace = false
    @State private var showingCreateWorkflow = false
    @State private var selectedActionSheetRequest: ActionRequest?
    @State private var selectedWorkflowPlan: WorkflowPlan?
    @State private var latestExecutionResult: ActionExecutionResult?

    public init(container: AppContainer, selectedTab: Binding<PrimaryTab>) {
        self.container = container
        self._selectedTab = selectedTab
    }

    private var connectedIntegrations: [RegisteredIntegration] {
        container.integrationRegistry.connectedIntegrations()
    }

    private var activeMCPServersCount: Int {
        container.mcpClient.servers.filter {
            container.mcpClient.connectionStates[$0.id]?.isConnected == true
        }.count
    }

    private var verifiedActionCount: Int {
        container.integrationRegistry.allExecutableCapabilities().count
    }

    private var detectedAppsCount: Int {
        container.discoveryService.apps.filter { $0.isInstalledOnDevice == true }.count
    }

    public var body: some View {
        NavigationStack {
            List {
                summaryMetricsSection
                workflowsSection
                integrationHealthSection
                notificationIntelligenceSection
                availableActionsSection
                recentActivitySection
            }
            .listStyle(.insetGrouped)
            .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
            .navigationTitle("NotifierAI")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingSimulator = true
                    } label: {
                        Label("Simulate Alert", systemImage: "bell.badge.plus")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingNativeWorkspace = true
                    } label: {
                        Label("Apple Services", systemImage: "iphone")
                    }
                }
            }
            .refreshable {
                container.discoveryService.reloadCatalog()
                container.permissionManager.refreshAllStatuses()
                container.integrationRegistry.rebuildRegistry()
                await container.intelligenceEngine.reanalyzeAll()
            }
            .sheet(isPresented: $showingSimulator) {
                NotificationSimulatorSheet(container: container)
            }
            .sheet(isPresented: $showingNativeWorkspace) {
                NativeWorkspaceView(container: container)
            }
            .sheet(isPresented: $showingCreateWorkflow) {
                CreateWorkflowSheet(container: container)
            }
            .sheet(item: $selectedActionSheetRequest) { req in
                ActionParameterSheet(container: container, request: req)
            }
            .sheet(item: $selectedWorkflowPlan) { plan in
                WorkflowRunnerSheet(container: container, plan: plan)
            }
            .sheet(item: $latestExecutionResult) { result in
                ActionResultDetailSheet(result: result, container: container)
            }
        }
    }

    // MARK: - Sections

    private var summaryMetricsSection: some View {
        Section {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 145, maximum: 220), spacing: 10)],
                spacing: 10
            ) {
                MetricTile(
                    title: "Detected Apps",
                    value: "\(detectedAppsCount)",
                    systemImage: "app.badge.checkmark",
                    tint: .blue
                )
                MetricTile(
                    title: "Active MCP",
                    value: "\(activeMCPServersCount)",
                    systemImage: "network",
                    tint: .green
                )
                MetricTile(
                    title: "Ready Actions",
                    value: "\(verifiedActionCount)",
                    systemImage: "bolt.circle",
                    tint: .orange
                )
                MetricTile(
                    title: "Processed Alerts",
                    value: "\(container.intelligenceEngine.notifications.count)",
                    systemImage: "tray.full",
                    tint: .purple
                )
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }

    private var workflowsSection: some View {
        Section {
            ForEach(container.workflowEngine.savedWorkflows.prefix(4)) { plan in
                Button {
                    container.workflowEngine.prepareSession(plan: plan)
                    selectedWorkflowPlan = plan
                } label: {
                    HStack(spacing: 12) {
                        AppSymbolBadge(systemImage: plan.iconSymbol, tint: .accentColor, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("\(plan.steps.count) steps • \(plan.summary)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: "play.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.vertical, 2)
                }
            }
        } header: {
            HStack {
                Text("Multi-Step Workflows")
                Spacer()
                Button {
                    showingCreateWorkflow = true
                } label: {
                    Label("New", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
            }
        }
    }

    private var integrationHealthSection: some View {
        Section("System & Intelligence Status") {
            HStack {
                Label("Intelligence Engine", systemImage: "cpu")
                Spacer()
                StatusPill(
                    title: container.intelligenceEngine.activeProvider.displayName,
                    color: .green
                )
            }

            HStack {
                Label("Claude Integration", systemImage: "sparkles")
                Spacer()
                StatusPill(
                    title: container.claudeConfig.connectionStatus.label,
                    color: .secondary
                )
            }

            Button {
                showingNativeWorkspace = true
            } label: {
                HStack {
                    Label("Apple Calendar, Reminders & Contacts", systemImage: "calendar")
                    Spacer()
                    let authorized = [
                        container.permissionManager.calendarState,
                        container.permissionManager.remindersState,
                        container.permissionManager.contactsState
                    ].filter { $0 == .authorized }.count
                    Text("\(authorized)/3 authorized")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .foregroundStyle(.primary)

            Button {
                selectedTab = .mcp
            } label: {
                HStack {
                    Label("Connected Services", systemImage: "link.circle")
                    Spacer()
                    Text("\(connectedIntegrations.count) active")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .foregroundStyle(.primary)
        }
    }

    private var notificationIntelligenceSection: some View {
        Section {
            if container.intelligenceEngine.notifications.isEmpty {
                ContentUnavailableView(
                    "No Ingested Alerts",
                    systemImage: "bell.slash",
                    description: Text("Add a sample notification in the Simulator to test local rule-based classification without an API key.")
                )
            } else {
                ForEach(container.intelligenceEngine.notifications.prefix(4)) { item in
                    NotificationIntelligenceRow(
                        notification: item,
                        onSelectSuggestion: { suggestion in
                            let req = ActionRequest(
                                appID: suggestion.appID,
                                appName: suggestion.appName,
                                capability: suggestion.capability,
                                parameters: suggestion.prefilledParameters,
                                sourceDescription: "Notification Suggestion"
                            )
                            triggerAction(req)
                        },
                        onRunWorkflow: {
                            if let plan = container.workflowEngine.contextualWorkflows(for: item).first {
                                container.workflowEngine.prepareSession(plan: plan)
                                selectedWorkflowPlan = plan
                            }
                        }
                    )
                }
            }
        } header: {
            HStack {
                Text("Notification Intelligence (Local)")
                Spacer()
                Button("Simulate") {
                    showingSimulator = true
                }
                .font(.caption.weight(.semibold))
            }
        } footer: {
            Text("iOS prevents third-party apps from reading notifications sent by other apps. Use the simulator or paste text to exercise the local NaturalLanguage pipeline and multi-step workflows.")
        }
    }

    private var availableActionsSection: some View {
        Section("Quick Verified Actions") {
            let quickActions = container.integrationRegistry.allExecutableCapabilities().prefix(5)
            if quickActions.isEmpty {
                Text("Connect an MCP server or grant Calendar/Reminders permissions to unlock quick actions.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(quickActions), id: \.capability.id) { item in
                    Button {
                        let req = ActionRequest(
                            appID: item.appID,
                            appName: item.appName,
                            capability: item.capability,
                            sourceDescription: "Home Quick Action"
                        )
                        triggerAction(req)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.capability.integrationType.systemImage)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.capability.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text("\(item.appName) • \(item.capability.integrationType.rawValue)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "play.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var recentActivitySection: some View {
        Section {
            if container.actionEngine.activityLog.isEmpty {
                Text("No actions executed yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(container.actionEngine.activityLog.prefix(4)) { entry in
                    HStack(spacing: 10) {
                        Image(systemName: entry.status.systemImage)
                            .foregroundStyle(entry.status.tintColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            Text(entry.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(entry.timestamp, style: .time)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        } header: {
            HStack {
                Text("Recent Activity")
                Spacer()
                Button("See All") {
                    selectedTab = .activity
                }
                .font(.caption.weight(.semibold))
            }
        }
    }

    private func triggerAction(_ request: ActionRequest) {
        if !request.capability.parameterHints.isEmpty || container.actionEngine.requiresConfirmation(for: request) {
            selectedActionSheetRequest = request
        } else {
            Task {
                latestExecutionResult = await container.actionEngine.execute(request)
            }
        }
    }
}

private struct NotificationIntelligenceRow: View {
    let notification: IngestedNotification
    let onSelectSuggestion: (ActionSuggestion) -> Void
    let onRunWorkflow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(notification.sourceAppName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                if let analysis = notification.analysis {
                    StatusPill(title: analysis.category.rawValue, color: .blue)
                }
                Spacer()
                Text(notification.receivedAt, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Text(notification.title)
                .font(.subheadline.weight(.semibold))
            Text(notification.body)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if let analysis = notification.analysis {
                if !analysis.entities.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(analysis.entities.prefix(4)) { entity in
                                Text("\(entity.kind.rawValue): \(entity.value)")
                                    .font(.caption2)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color(.tertiarySystemFill), in: Capsule())
                            }
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            onRunWorkflow()
                        } label: {
                            Label("Run Workflow", systemImage: "arrow.triangle.branch")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        ForEach(analysis.suggestions.prefix(3)) { suggestion in
                            Button {
                                onSelectSuggestion(suggestion)
                            } label: {
                                Label(suggestion.title, systemImage: suggestion.capability.integrationType.systemImage)
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .tint(suggestion.isAvailableNow ? .accentColor : .secondary)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

public struct ActionResultDetailSheet: View {
    let result: ActionExecutionResult
    let container: AppContainer
    @Environment(\.dismiss) private var dismiss
    @State private var chainedRequest: ActionRequest?

    public init(result: ActionExecutionResult, container: AppContainer) {
        self.result = result
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    StructuredResponseView(
                        result: result,
                        container: container,
                        onTriggerFollowUp: { followUp in
                            chainedRequest = ActionRequest(
                                appID: followUp.appID,
                                appName: followUp.appName,
                                capability: followUp.capability,
                                parameters: followUp.parameters,
                                sourceDescription: "Follow-Up Action"
                            )
                        }
                    )
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Action Outcome")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $chainedRequest) { req in
                ActionParameterSheet(container: container, request: req)
            }
        }
    }
}
