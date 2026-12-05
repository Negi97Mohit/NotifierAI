import SwiftUI

public struct AppProfileDetailView: View {
    @Bindable var container: AppContainer
    let app: AppProfile

    @State private var showingAddIntegration = false
    @State private var newServiceName = ""
    @State private var newIntegrationType: IntegrationType = .shortcuts
    @State private var newEndpointOrScheme = ""
    @State private var newShortcutName = ""
    @State private var newCapabilityTitle = ""

    @State private var pendingAction: ActionRequest?
    @State private var showingConfirm = false
    @State private var executionOutcome: ActionExecutionResult?

    public init(container: AppContainer, app: AppProfile) {
        self.container = container
        self.app = app
    }

    private var integrations: [RegisteredIntegration] {
        container.integrationRegistry.integrations(forAppID: app.id)
    }

    private var allCapabilities: [AppCapability] {
        var combined = app.capabilities
        for integration in integrations {
            for cap in integration.capabilities where !combined.contains(where: { $0.id == cap.id }) {
                combined.append(cap)
            }
        }
        return combined
    }

    public var body: some View {
        List {
            headerSection
            metadataSection
            integrationsSection
            capabilitiesSection

            if app.isUserRegistered {
                Section {
                    Button("Delete Custom Application", role: .destructive) {
                        container.discoveryService.deleteCustomApp(id: app.id)
                        container.integrationRegistry.rebuildRegistry()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(app.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingAddIntegration = true
                } label: {
                    Label("Add Service", systemImage: "plus.circle")
                }
            }
        }
        .sheet(isPresented: $showingAddIntegration) {
            addIntegrationSheet
        }
        .sheet(item: $executionOutcome) { result in
            ActionResultDetailSheet(result: result, shortcutsService: container.shortcutsService)
        }
        .confirmationDialog(
            "Confirm Action",
            isPresented: $showingConfirm,
            titleVisibility: .visible,
            presenting: pendingAction
        ) { req in
            Button("Execute \(req.capability.title)") {
                Task {
                    executionOutcome = await container.actionEngine.execute(req)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { req in
            Text("Run '\(req.capability.title)' via \(req.capability.integrationType.rawValue)?")
        }
    }

    private var headerSection: some View {
        Section {
            HStack(spacing: 14) {
                AppSymbolBadge(systemImage: app.iconSymbol, tint: .accentColor, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name)
                        .font(.title3.weight(.semibold))
                    Text("\(app.category.rawValue) • \(app.discoverySource.rawValue)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        if app.isInstalledOnDevice == true {
                            StatusPill(title: "Detected on iPhone", color: .green)
                        } else if app.isInstalledOnDevice == false {
                            StatusPill(title: "Not Detected", color: .secondary)
                        } else {
                            StatusPill(title: "Unprobed / Manual", color: .orange)
                        }
                    }
                }
            }
            .padding(.vertical, 4)

            Text(app.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var metadataSection: some View {
        Section("Profile Metadata") {
            if let bundleID = app.bundleIdentifier {
                LabeledContent("Bundle Identifier", value: bundleID)
            }
            if let scheme = app.urlScheme {
                LabeledContent("URL Scheme", value: scheme)
            }
            if !app.supportedIntegrationTypes.isEmpty {
                LabeledContent("Supported Methods", value: app.supportedIntegrationTypes.map(\.rawValue).joined(separator: ", "))
            }
            if !app.requiredPermissions.isEmpty {
                LabeledContent("Permissions", value: app.requiredPermissions.map(\.rawValue).joined(separator: ", "))
            }
            if let docs = app.documentationURL, let url = URL(string: docs) {
                Link(destination: url) {
                    Label("Official Integration Documentation", systemImage: "safari")
                }
            }
        }
    }

    private var integrationsSection: some View {
        Section("Connected Services (\(integrations.count))") {
            if integrations.isEmpty {
                Text("No active integrations attached yet. Tap '+' to attach a Shortcut, REST endpoint, or link an MCP server from the MCP tab.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(integrations) { integration in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label(integration.serviceName, systemImage: integration.integrationType.systemImage)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            StatusPill(title: integration.status.rawValue, color: integration.status.tintColor)
                        }
                        if let statusMessage = integration.statusMessage {
                            Text(statusMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var capabilitiesSection: some View {
        Section("Available Actions & Capabilities (\(allCapabilities.count))") {
            if allCapabilities.isEmpty {
                Text("No verified actions are available until an integration (MCP tool, URL scheme, Shortcut, or native framework) is connected.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(allCapabilities) { cap in
                    Button {
                        let req = ActionRequest(
                            appID: app.id,
                            appName: app.name,
                            capability: cap,
                            sourceDescription: "App Profile"
                        )
                        if container.actionEngine.requiresConfirmation(for: req) {
                            pendingAction = req
                            showingConfirm = true
                        } else {
                            Task {
                                executionOutcome = await container.actionEngine.execute(req)
                            }
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(cap.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text(cap.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    StatusPill(title: cap.integrationType.rawValue, color: .blue)
                                    if !cap.isVerifiedExecutable {
                                        StatusPill(title: "Not Connected", color: .orange)
                                    }
                                }
                            }
                            Spacer()
                            Image(systemName: "play.circle")
                                .foregroundStyle(cap.isVerifiedExecutable ? Color.accentColor : Color.secondary)
                        }
                    }
                }
            }
        }
    }

    private var addIntegrationSheet: some View {
        NavigationStack {
            Form {
                Section("Service Binding for \(app.name)") {
                    TextField("Service Name (e.g. Order Webhook, Shortcut)", text: $newServiceName)
                    Picker("Integration Type", selection: $newIntegrationType) {
                        ForEach([IntegrationType.shortcuts, .urlScheme, .restAPI, .manual]) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                }

                Section("Configuration") {
                    if newIntegrationType == .shortcuts {
                        TextField("Exact Apple Shortcut Name", text: $newShortcutName)
                    } else if newIntegrationType == .restAPI {
                        TextField("HTTPS Endpoint URL", text: $newEndpointOrScheme)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    } else {
                        TextField("URL Scheme or Reference", text: $newEndpointOrScheme)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                    TextField("Action Title (e.g. Check Status)", text: $newCapabilityTitle)
                }
            }
            .navigationTitle("Connect Service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingAddIntegration = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        container.integrationRegistry.addCustomIntegration(
                            appID: app.id,
                            appName: app.name,
                            serviceName: newServiceName.isEmpty ? "\(app.name) Custom Service" : newServiceName,
                            integrationType: newIntegrationType,
                            endpointURL: newEndpointOrScheme.isEmpty ? nil : newEndpointOrScheme,
                            shortcutName: newShortcutName.isEmpty ? nil : newShortcutName,
                            capabilityTitle: newCapabilityTitle.isEmpty ? "Run \(newIntegrationType.rawValue)" : newCapabilityTitle,
                            capabilitySummary: "User-configured \(newIntegrationType.rawValue) integration for \(app.name)."
                        )
                        showingAddIntegration = false
                    }
                }
            }
        }
    }
}
