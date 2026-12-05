import SwiftUI

public struct ManualAppRegistrationView: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var storeQuery = ""
    @State private var storeResults: [AppStoreSearchResult] = []
    @State private var isSearchingStore = false
    @State private var storeError: String?

    @State private var name = ""
    @State private var bundleIdentifier = ""
    @State private var urlScheme = ""
    @State private var category: AppCategory = .other
    @State private var summary = ""
    @State private var documentationURL = ""
    @State private var keywordsText = ""
    @State private var verifiedInstalledOnDevice: Bool?
    @State private var probeFeedback: String?

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    PlatformNoticeBanner(
                        title: "Alternative App Discovery",
                        message: "iOS caps automatic probing at 50 URL schemes in LSApplicationQueriesSchemes. Search Apple's public App Store directory below or enter any app manually, then test-launch its URL scheme to verify installation.",
                        systemImage: "magnifyingglass.circle"
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section("App Store Lookup (No API Key)") {
                    HStack {
                        TextField("App name or apps.apple.com link", text: $storeQuery)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button {
                            Task { await performStoreLookup() }
                        } label: {
                            if isSearchingStore {
                                ProgressView()
                            } else {
                                Text("Lookup")
                            }
                        }
                        .disabled(storeQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearchingStore)
                    }

                    if let storeError {
                        Text(storeError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    ForEach(storeResults.prefix(5)) { item in
                        Button {
                            applyStoreResult(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(item.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    StatusPill(title: item.mappedCategory.rawValue, color: .blue)
                                }
                                Text("\(item.bundleIdentifier) • \(item.sellerName)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section("Application Details") {
                    TextField("Application Name (Required)", text: $name)
                    Picker("Category", selection: $category) {
                        ForEach(AppCategory.allCases) { cat in
                            Label(cat.rawValue, systemImage: cat.systemImage).tag(cat)
                        }
                    }
                    TextField("Description", text: $summary, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Technical Identifiers & Verification") {
                    TextField("Bundle Identifier (e.g. com.example.app)", text: $bundleIdentifier)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("URL Scheme (e.g. myapp://)", text: $urlScheme)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    if !urlScheme.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            Task { await testSchemeLaunch() }
                        } label: {
                            Label("Test URL Scheme on iPhone", systemImage: "arrow.up.forward.app")
                        }
                    }

                    if let probeFeedback {
                        Text(probeFeedback)
                            .font(.caption)
                            .foregroundStyle(verifiedInstalledOnDevice == true ? .green : .orange)
                    }

                    TextField("Documentation URL", text: $documentationURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("Keywords (comma-separated)", text: $keywordsText)
                }
            }
            .navigationTitle("Add Application")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Register") {
                        let keywords = keywordsText
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        _ = container.discoveryService.registerManualApp(
                            name: name,
                            bundleIdentifier: bundleIdentifier,
                            urlScheme: urlScheme,
                            category: category,
                            summary: summary,
                            documentationURL: documentationURL,
                            keywords: keywords,
                            verifiedInstalled: verifiedInstalledOnDevice
                        )
                        container.integrationRegistry.rebuildRegistry()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func performStoreLookup() async {
        isSearchingStore = true
        storeError = nil
        defer { isSearchingStore = false }
        do {
            storeResults = try await container.appStoreLookup.search(query: storeQuery, limit: 6)
            if storeResults.isEmpty {
                storeError = "No matching iOS apps found on the App Store."
            }
        } catch {
            storeError = error.localizedDescription
        }
    }

    private func applyStoreResult(_ item: AppStoreSearchResult) {
        name = item.name
        bundleIdentifier = item.bundleIdentifier
        category = item.mappedCategory
        summary = item.summary
        documentationURL = item.storeURL
        if urlScheme.isEmpty {
            urlScheme = item.suggestedScheme
        }
        keywordsText = [item.name.lowercased(), item.primaryGenre.lowercased(), item.sellerName.lowercased()]
            .joined(separator: ", ")
        verifiedInstalledOnDevice = nil
        probeFeedback = "Imported metadata from App Store. Tap 'Test URL Scheme on iPhone' to verify installation."
    }

    private func testSchemeLaunch() async {
        let opened = await container.discoveryService.testLaunchScheme(urlScheme)
        verifiedInstalledOnDevice = opened
        probeFeedback = opened
            ? "iOS opened \(urlScheme) — verified installed on this device."
            : "iOS could not open \(urlScheme). Verify the exact URL scheme or install the app."
    }
}
