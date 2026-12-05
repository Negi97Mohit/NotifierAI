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
    @State private var newRESTMethod: HTTPMethodKind = .get
    @State private var newAuthRequirement: AuthRequirement = .none
    @State private var newAuthHeaderName = "Authorization"
    @State private var newAuthSecret = ""
    @State private var newRESTBodyTemplate = ""

    @State private var selectedActionSheetRequest: ActionRequest?
    @State private var executionOutcome: ActionExecutionResult?
    @State private var schemeProbeMessage: String?

    public init(container: AppContainer, app: AppProfile) {
        self.container = container
        self.app = app
    }

    private var liveApp: AppProfile {
        container.discoveryService.app(withID: app.id) ?? app
    }

    private var integrations: [RegisteredIntegration] {
        container.integrationRegistry.integrations(forAppID: liveApp.id)
    }

    private var allCapabilities: [AppCapability] {
        var combined = liveApp.capabilities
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

            if liveApp.isUserRegistered {
                Section {
                    Button("Delete Custom Application", role: .destructive) {
                        container.discoveryService.deleteCustomApp(id: liveApp.id)
                        container.integrationRegistry.rebuildRegistry()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
        .navigationTitle(liveApp.name)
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
        .sheet(item: $selectedActionSheetRequest) { req in
            ActionParameterSheet(container: container, request: req)
        }
        .sheet(item: $executionOutcome) { result in
            ActionResultDetailSheet(result: result, container: container)
        }
    }

    private var headerSection: some View {
        Section {
            HStack(spacing: 14) {
                let tint = liveApp.brandTintHex.flatMap(Color.init(hex:)) ?? .accentColor
                AppProfileIcon(artworkURL: liveApp.artworkURL, systemImage: liveApp.iconSymbol, tint: tint, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(liveApp.name)
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                    Text(liveApp.category.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if liveApp.isInstalledOnDevice == true {
                            StatusPill(title: "Installed", color: .green)
                        } else if liveApp.isInstalledOnDevice == false {
                            StatusPill(title: "Not Detected", color: .secondary)
                        } else {
                            StatusPill(title: "Manual", color: .orange)
                        }
                    }
                }
            }
            .padding(.vertical, 4)

            Text(liveApp.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let scheme = liveApp.urlScheme, !scheme.isEmpty, liveApp.isInstalledOnDevice != true {
                Button {
                    Task {
                        let ok = await container.discoveryService.testLaunchScheme(scheme)
                        container.discoveryService.markAppVerifiedInstalled(id: liveApp.id, installed: ok)
                        container.integrationRegistry.rebuildRegistry()
                        schemeProbeMessage = ok
                            ? "Launched \(scheme) — verified on this iPhone."
                            : "Could not open \(scheme) on this device."
                    }
                } label: {
                    Label("Test Launch \(scheme) on Device", systemImage: "arrow.up.forward.app")
                }
            }

            if let schemeProbeMessage {
                Text(schemeProbeMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var metadataSection: some View {
        Section("Profile Metadata") {
            if let bundleID = liveApp.bundleIdentifier {
                LabeledContent("Bundle Identifier", value: bundleID)
            }
            if let scheme = liveApp.urlScheme {
                LabeledContent("URL Scheme", value: scheme)
            }
            if !liveApp.supportedIntegrationTypes.isEmpty {
                LabeledContent("Supported Methods", value: liveApp.supportedIntegrationTypes.map(\.rawValue).joined(separator: ", "))
            }
            if !liveApp.requiredPermissions.isEmpty {
                LabeledContent("Permissions", value: liveApp.requiredPermissions.map(\.rawValue).joined(separator: ", "))
            }
            if let docs = liveApp.documentationURL, let url = URL(string: docs) {
                Link(destination: url) {
                    Label("Official Documentation / Listing", systemImage: "safari")
                }
            }
        }
    }

    private var integrationsSection: some View {
        Section("Connected Services (\(integrations.count))") {
            if integrations.isEmpty {
                Text("No active integrations attached yet. Tap '+' to attach a REST API, Shortcut, URL template, or link an MCP server from the MCP tab.")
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
                .onDelete { offsets in
                    let customIDs = Set(integrations.filter { $0.mcpServerID == nil && $0.integrationType != .nativeFramework && $0.integrationType != .urlScheme }.map(\.id))
                    for idx in offsets {
                        let candidate = integrations[idx]
                        if customIDs.contains(candidate.id) || candidate.restConfig != nil || candidate.shortcutName != nil {
                            container.integrationRegistry.removeCustomIntegration(id: candidate.id)
                        }
                    }
                }
            }
        }
    }

    private var capabilitiesSection: some View {
        Section("Available Actions & Capabilities (\(allCapabilities.count))") {
            if allCapabilities.isEmpty {
                Text("No verified actions are available until an integration (MCP tool, REST endpoint, URL scheme, Shortcut, or native framework) is connected.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(allCapabilities) { cap in
                    Button {
                        let req = ActionRequest(
                            appID: liveApp.id,
                            appName: liveApp.name,
                            capability: cap,
                            sourceDescription: "App Profile"
                        )
                        if !cap.parameterHints.isEmpty || container.actionEngine.requiresConfirmation(for: req) {
                            selectedActionSheetRequest = req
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
                Section("Service Binding for \(liveApp.name)") {
                    TextField("Service Name (e.g. Order API, Shortcut)", text: $newServiceName)
                    Picker("Integration Type", selection: $newIntegrationType) {
                        ForEach([IntegrationType.restAPI, .shortcuts, .urlScheme, .manual]) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                }

                Section("Configuration") {
                    if newIntegrationType == .shortcuts {
                        TextField("Exact Apple Shortcut Name", text: $newShortcutName)
                    } else if newIntegrationType == .restAPI {
                        Picker("HTTP Method", selection: $newRESTMethod) {
                            ForEach(HTTPMethodKind.allCases) { method in
                                Text(method.rawValue).tag(method)
                            }
                        }
                        TextField("HTTPS URL (supports {{param}})", text: $newEndpointOrScheme)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        if newRESTMethod != .get {
                            TextField("JSON Body Template (e.g. {\"id\":\"{{id}}\"})", text: $newRESTBodyTemplate, axis: .vertical)
                                .lineLimit(2...5)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                    } else {
                        TextField("URL or Deep-Link Template (supports {{param}})", text: $newEndpointOrScheme)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                    TextField("Action Title (e.g. Check Status)", text: $newCapabilityTitle)
                }

                if newIntegrationType == .restAPI {
                    Section("Authentication (iOS Keychain)") {
                        Picker("Auth Type", selection: $newAuthRequirement) {
                            ForEach([AuthRequirement.none, .bearerToken, .apiKeyHeader]) { auth in
                                Text(auth.rawValue).tag(auth)
                            }
                        }
                        if newAuthRequirement != .none {
                            if newAuthRequirement == .apiKeyHeader {
                                TextField("Header Name (e.g. X-API-Key)", text: $newAuthHeaderName)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                            }
                            SecureField("Token / API Key", text: $newAuthSecret)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                    }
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
                        let restConfig: RESTEndpointConfig? = newIntegrationType == .restAPI
                            ? RESTEndpointConfig(
                                method: newRESTMethod,
                                bodyTemplate: newRESTBodyTemplate.isEmpty ? nil : newRESTBodyTemplate,
                                authHeaderName: newAuthRequirement == .bearerToken ? "Authorization" : newAuthHeaderName
                            )
                            : nil
                        container.integrationRegistry.addCustomIntegration(
                            appID: liveApp.id,
                            appName: liveApp.name,
                            serviceName: newServiceName.isEmpty ? "\(liveApp.name) Custom Service" : newServiceName,
                            integrationType: newIntegrationType,
                            endpointURL: newEndpointOrScheme.isEmpty ? nil : newEndpointOrScheme,
                            shortcutName: newShortcutName.isEmpty ? nil : newShortcutName,
                            capabilityTitle: newCapabilityTitle.isEmpty ? "Run \(newIntegrationType.rawValue)" : newCapabilityTitle,
                            capabilitySummary: "User-configured \(newIntegrationType.rawValue) integration for \(liveApp.name).",
                            restConfig: restConfig,
                            authRequirement: newIntegrationType == .restAPI ? newAuthRequirement : .none,
                            authSecret: newAuthSecret
                        )
                        resetAddForm()
                        showingAddIntegration = false
                    }
                }
            }
        }
    }

    private func resetAddForm() {
        newServiceName = ""
        newEndpointOrScheme = ""
        newShortcutName = ""
        newCapabilityTitle = ""
        newAuthSecret = ""
        newRESTBodyTemplate = ""
    }
}
