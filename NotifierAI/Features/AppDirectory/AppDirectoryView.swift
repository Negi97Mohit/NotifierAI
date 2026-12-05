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
            .navigationTitle("Apps")
            .searchable(text: $searchText, prompt: "Search apps or categories")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        container.discoveryService.reloadCatalog()
                        container.integrationRegistry.rebuildRegistry()
                        container.actionEngine.logCustomActivity(
                            kind: .discoveryScan,
                            title: "App Scan Complete",
                            subtitle: "\(container.discoveryService.detectedSchemeCount) installed app(s) detected",
                            status: .succeeded,
                            detail: "Probed \(container.discoveryService.queriedSchemeCount)/\(AppDiscoveryService.appleSchemeLimit) permitted schemes."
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
            .alert("iOS App Discovery", isPresented: $showingDiscoveryNotice) {
                Button("Search App Store") { showingManualRegistration = true }
                Button("OK", role: .cancel) {}
            } message: {
                Text("iOS allows checking up to 50 URL schemes for installed apps. Use '+' to look up any other app on the App Store or add a custom integration.")
            }
        }
    }

    private var discoveryStatusCard: some View {
        HStack(spacing: 12) {
            AppSymbolBadge(systemImage: "checkmark.shield", tint: .blue, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(container.discoveryService.detectedSchemeCount) Installed Apps Found")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("Checked \(container.discoveryService.queriedSchemeCount)/\(AppDiscoveryService.appleSchemeLimit) iOS schemes • Tap + for any app")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button {
                showingDiscoveryNotice = true
            } label: {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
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
                .lineLimit(1)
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

    private var iconTint: Color {
        if let hex = app.brandTintHex, let color = Color(hex: hex) {
            return color
        }
        return app.isInstalledOnDevice == true ? .blue : .gray
    }

    var body: some View {
        HStack(spacing: 12) {
            AppProfileIcon(
                artworkURL: app.artworkURL,
                systemImage: app.iconSymbol,
                tint: iconTint,
                size: 38
            )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(app.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if app.isInstalledOnDevice == true {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption2)
                            .foregroundStyle(.green)
                            .accessibilityLabel("Installed")
                    }
                }
                Text(app.category.rawValue)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            StatusPill(title: primaryStatus.shortLabel, color: primaryStatus.tintColor)
        }
        .padding(.vertical, 2)
    }
}
