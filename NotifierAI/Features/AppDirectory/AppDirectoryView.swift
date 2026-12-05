import SwiftUI

public struct AppDirectoryView: View {
    @Bindable var container: AppContainer
    @State private var searchText = ""
    @State private var selectedCategory: AppCategory? = nil
    @State private var showingManualRegistration = false
    @State private var showingDiscoveryNotice = false

    public init(container: AppContainer) {
        self.container = container
    }

    private var filteredApps: [AppProfile] {
        container.discoveryService.apps.filter { app in
            let matchesCategory = selectedCategory == nil || app.category == selectedCategory
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchesSearch = query.isEmpty ||
                app.name.lowercased().contains(query) ||
                app.summary.lowercased().contains(query) ||
                app.category.rawValue.lowercased().contains(query) ||
                app.keywords.contains(where: { $0.lowercased().contains(query) })
            return matchesCategory && matchesSearch
        }
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    discoveryStatusCard
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            categoryChip(title: "All", category: nil)
                            ForEach(AppCategory.allCases) { category in
                                categoryChip(title: category.rawValue, category: category)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                }

                Section("Applications (\(filteredApps.count))") {
                    if filteredApps.isEmpty {
                        ContentUnavailableView.search(text: searchText)
                    } else {
                        ForEach(filteredApps) { app in
                            NavigationLink {
                                AppProfileDetailView(container: container, app: app)
                            } label: {
                                AppDirectoryRow(
                                    app: app,
                                    integrations: container.integrationRegistry.integrations(forAppID: app.id)
                                )
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
            .navigationTitle("App Directory")
            .searchable(text: $searchText, prompt: "Search apps, categories, capabilities")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        container.discoveryService.reloadCatalog()
                        container.integrationRegistry.rebuildRegistry()
                        container.actionEngine.logCustomActivity(
                            kind: .discoveryScan,
                            title: "Application Discovery Scan",
                            subtitle: "Detected \(container.discoveryService.detectedSchemeCount) app(s) via \(container.discoveryService.queriedSchemeCount) permitted scheme(s)",
                            status: .succeeded,
                            detail: "Used UIApplication.canOpenURL within Info.plist LSApplicationQueriesSchemes limits."
                        )
                    } label: {
                        Label("Rescan", systemImage: "arrow.clockwise")
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingManualRegistration = true
                    } label: {
                        Label("Add App", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingManualRegistration) {
                ManualAppRegistrationView(container: container)
            }
            .alert("iOS App Discovery Rules", isPresented: $showingDiscoveryNotice) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Apple restricts third-party apps from enumerating all installed applications. NotifierAI uses permitted iOS APIs: native framework checks (EventKit, Contacts) and UIApplication.canOpenURL for \(container.discoveryService.declaredQuerySchemes.count) schemes in LSApplicationQueriesSchemes (Apple limits apps to 50). Use '+' to manually register any other app.")
            }
        }
    }

    private var discoveryStatusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Permitted iOS Discovery", systemImage: "shield.checkered")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Why?") {
                    showingDiscoveryNotice = true
                }
                .font(.caption.weight(.semibold))
            }
            Text("Detected \(container.discoveryService.detectedSchemeCount) installed URL-scheme apps across \(container.discoveryService.queriedSchemeCount)/\(AppDiscoveryService.appleSchemeLimit) permitted scheme probes, plus native Apple frameworks and \(container.discoveryService.apps.filter(\.isUserRegistered).count) App Store / manually registered app(s).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func categoryChip(title: String, category: AppCategory?) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            withAnimation(.snappy) {
                selectedCategory = category
            }
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(isSelected ? .white : .primary)
                .background(isSelected ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct AppDirectoryRow: View {
    let app: AppProfile
    let integrations: [RegisteredIntegration]

    private var primaryStatus: ConnectionStatus {
        if integrations.contains(where: { $0.status == .connected }) { return .connected }
        if integrations.contains(where: { $0.status == .available }) { return .available }
        if integrations.contains(where: { $0.status == .requiresPermission }) { return .requiresPermission }
        return .disconnected
    }

    var body: some View {
        HStack(spacing: 12) {
            AppSymbolBadge(systemImage: app.iconSymbol, tint: app.isInstalledOnDevice == true ? .blue : .gray)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.body.weight(.medium))
                    if app.isInstalledOnDevice == true {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                            .accessibilityLabel("Detected on device")
                    }
                }
                Text(app.category.rawValue)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            StatusPill(title: primaryStatus.rawValue, color: primaryStatus.tintColor)
        }
        .padding(.vertical, 2)
    }
}
