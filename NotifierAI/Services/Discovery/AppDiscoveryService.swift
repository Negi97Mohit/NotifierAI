import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// Discovers applications within Apple's iOS sandbox boundaries:
/// 1. Native system frameworks available on-device (EventKit, Contacts, Shortcuts).
/// 2. Permitted URL scheme probing via `UIApplication.shared.canOpenURL(_:)` for schemes declared in `LSApplicationQueriesSchemes`.
/// 3. Extensible JSON capability manifests (`DefaultAppManifests.json`).
/// 4. User-registered manual applications persisted in `LocalStore`.
///
/// iOS does NOT permit third-party apps to enumerate all installed applications or private bundle IDs.
@MainActor
@Observable
public final class AppDiscoveryService {
    public private(set) var apps: [AppProfile] = []
    public private(set) var lastScanDate: Date?
    public private(set) var queriedSchemeCount: Int = 0
    public private(set) var detectedSchemeCount: Int = 0
    public private(set) var declaredQuerySchemes: [String] = []
    public static let appleSchemeLimit = 50

    private let store: LocalStore

    public init(store: LocalStore) {
        self.store = store
        self.declaredQuerySchemes = Self.loadDeclaredSchemesFromInfoPlist()
        reloadCatalog()
    }

    /// Loads bundled JSON manifests, merges persisted manual apps, and checks URL schemes via iOS APIs.
    public func reloadCatalog() {
        var mergedByID: [String: AppProfile] = [:]

        for manifestApp in loadBundledManifestApps() {
            mergedByID[manifestApp.id] = manifestApp
        }

        for customApp in store.loadCustomApps() {
            mergedByID[customApp.id] = customApp
        }

        var list = Array(mergedByID.values)
        var probed = 0
        var detected = 0

        for index in list.indices {
            if list[index].discoverySource == .nativeSystem {
                list[index].isInstalledOnDevice = true
                continue
            }

            if let rawScheme = list[index].urlScheme, !rawScheme.isEmpty {
                let normalized = Self.normalizedProbeURLString(for: rawScheme)
                let schemeName = Self.extractSchemeName(from: normalized)
                let isDeclared = declaredQuerySchemes.contains(schemeName.lowercased())

                if isDeclared, let url = URL(string: normalized) {
                    probed += 1
                    let installed = canOpenURLOnDevice(url)
                    list[index].isInstalledOnDevice = installed
                    if installed { detected += 1 }
                } else {
                    // Scheme not listed in Info.plist LSApplicationQueriesSchemes (iOS limits to 50)
                    list[index].isInstalledOnDevice = nil
                }
            }
        }

        list.sort { lhs, rhs in
            if (lhs.isInstalledOnDevice ?? false) != (rhs.isInstalledOnDevice ?? false) {
                return (lhs.isInstalledOnDevice ?? false) && !(rhs.isInstalledOnDevice ?? false)
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        self.apps = list
        self.queriedSchemeCount = probed
        self.detectedSchemeCount = detected
        self.lastScanDate = Date()
    }

    public func registerManualApp(
        name: String,
        bundleIdentifier: String?,
        urlScheme: String?,
        category: AppCategory,
        summary: String,
        documentationURL: String?,
        keywords: [String],
        artworkURL: String? = nil,
        verifiedInstalled: Bool? = nil
    ) -> AppProfile {
        let slug = name
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: ".", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let id = "custom.\(slug.isEmpty ? UUID().uuidString.lowercased() : slug).\(UUID().uuidString.prefix(4).lowercased())"

        var integrationTypes: [IntegrationType] = [.manual]
        var capabilities: [AppCapability] = []

        if let scheme = urlScheme?.trimmingCharacters(in: .whitespacesAndNewlines), !scheme.isEmpty {
            integrationTypes.insert(.urlScheme, at: 0)
            capabilities.append(
                AppCapability(
                    id: "\(id).open",
                    title: "Open \(name)",
                    summary: "Launch \(name) via \(scheme).",
                    integrationType: .urlScheme,
                    actionIdentifier: "url.open",
                    sensitivity: .readOnly,
                    isVerifiedExecutable: true
                )
            )
        }

        let profile = AppProfile(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            bundleIdentifier: bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            urlScheme: urlScheme?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            category: category,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "User-registered application profile."
                : summary.trimmingCharacters(in: .whitespacesAndNewlines),
            iconSymbol: category.systemImage,
            artworkURL: artworkURL?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            documentationURL: documentationURL?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            supportedIntegrationTypes: integrationTypes,
            capabilities: capabilities,
            requiredPermissions: [],
            discoverySource: .manualRegistration,
            isInstalledOnDevice: verifiedInstalled,
            isUserRegistered: true,
            keywords: keywords
        )

        store.saveCustomApp(profile)
        reloadCatalog()
        return profile
    }

    /// Legitimate on-demand launch test for URL schemes beyond the 50-entry LSApplicationQueriesSchemes cap.
    /// `UIApplication.shared.open` works for any valid scheme installed on the device even if not in Info.plist.
    public func testLaunchScheme(_ rawScheme: String) async -> Bool {
        let normalized = Self.normalizedProbeURLString(for: rawScheme.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let url = URL(string: normalized), !normalized.isEmpty else { return false }
        #if canImport(UIKit)
        return await UIApplication.shared.open(url)
        #else
        return false
        #endif
    }

    public func markAppVerifiedInstalled(id: String, installed: Bool) {
        if var custom = store.loadCustomApps().first(where: { $0.id == id }) {
            custom.isInstalledOnDevice = installed
            store.saveCustomApp(custom)
            reloadCatalog()
        } else if let idx = apps.firstIndex(where: { $0.id == id }) {
            apps[idx].isInstalledOnDevice = installed
        }
    }

    public func deleteCustomApp(id: String) {
        store.deleteCustomApp(id: id)
        reloadCatalog()
    }

    public func app(withID id: String) -> AppProfile? {
        apps.first { $0.id == id }
    }

    public func apps(in category: AppCategory?) -> [AppProfile] {
        guard let category else { return apps }
        return apps.filter { $0.category == category }
    }

    // MARK: - Private Helpers

    private func loadBundledManifestApps() -> [AppProfile] {
        guard let url = Bundle.main.url(forResource: "DefaultAppManifests", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(AppManifestBundle.self, from: data) else {
            return []
        }
        return decoded.applications
    }

    private func canOpenURLOnDevice(_ url: URL) -> Bool {
        #if canImport(UIKit)
        return UIApplication.shared.canOpenURL(url)
        #else
        return false
        #endif
    }

    private static func loadDeclaredSchemesFromInfoPlist() -> [String] {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String] else {
            return []
        }
        return raw.map { $0.lowercased() }
    }

    private static func normalizedProbeURLString(for raw: String) -> String {
        if raw.contains("://") || raw.hasSuffix(":") {
            return raw
        }
        return "\(raw)://"
    }

    private static func extractSchemeName(from urlString: String) -> String {
        if let colonIndex = urlString.firstIndex(of: ":") {
            return String(urlString[..<colonIndex])
        }
        return urlString
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
