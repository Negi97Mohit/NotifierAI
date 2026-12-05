import SwiftUI

public struct ManualAppRegistrationView: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var bundleIdentifier = ""
    @State private var urlScheme = ""
    @State private var category: AppCategory = .other
    @State private var summary = ""
    @State private var documentationURL = ""
    @State private var keywordsText = ""

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    PlatformNoticeBanner(
                        title: "Manual Application Registration",
                        message: "Because iOS does not allow third-party apps to list all installed applications, you can register any app or service manually here and later attach MCP servers, Shortcuts, or URL schemes.",
                        systemImage: "plus.app"
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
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

                Section("Technical Identifiers (Optional)") {
                    TextField("Bundle Identifier (e.g. com.example.app)", text: $bundleIdentifier)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("URL Scheme (e.g. myapp://)", text: $urlScheme)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("Documentation URL", text: $documentationURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("Keywords (comma-separated)", text: $keywordsText)
                }
            }
            .navigationTitle("Register Application")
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
                            keywords: keywords
                        )
                        container.integrationRegistry.rebuildRegistry()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
