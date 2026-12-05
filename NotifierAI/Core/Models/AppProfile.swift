import Foundation

/// How an application entry entered the NotifierAI App Directory.
public enum DiscoverySource: String, Codable, Sendable {
    case nativeSystem = "iOS System Framework"
    case urlSchemeProbe = "URL Scheme Probe"
    case manifestCatalog = "Capability Manifest"
    case mcpServer = "MCP Server"
    case manualRegistration = "Manual Registration"
}

/// Structured, data-driven profile for an application or service in the App Directory.
/// Adding new applications only requires adding JSON manifest records or registering
/// entries at runtime—no code changes are necessary.
public struct AppProfile: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var bundleIdentifier: String?
    public var urlScheme: String?
    public var category: AppCategory
    public var summary: String
    public var iconSymbol: String
    public var artworkURL: String?
    public var brandTintHex: String?
    public var documentationURL: String?
    public var supportedIntegrationTypes: [IntegrationType]
    public var capabilities: [AppCapability]
    public var requiredPermissions: [PermissionScope]
    public var discoverySource: DiscoverySource
    public var isInstalledOnDevice: Bool?
    public var isUserRegistered: Bool
    public var keywords: [String]
    public var mcpServerTemplateURL: String?

    public init(
        id: String,
        name: String,
        bundleIdentifier: String? = nil,
        urlScheme: String? = nil,
        category: AppCategory,
        summary: String,
        iconSymbol: String = "app.dashed",
        artworkURL: String? = nil,
        brandTintHex: String? = nil,
        documentationURL: String? = nil,
        supportedIntegrationTypes: [IntegrationType] = [],
        capabilities: [AppCapability] = [],
        requiredPermissions: [PermissionScope] = [],
        discoverySource: DiscoverySource = .manifestCatalog,
        isInstalledOnDevice: Bool? = nil,
        isUserRegistered: Bool = false,
        keywords: [String] = [],
        mcpServerTemplateURL: String? = nil
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.urlScheme = urlScheme
        self.category = category
        self.summary = summary
        self.iconSymbol = iconSymbol
        self.artworkURL = artworkURL
        self.brandTintHex = brandTintHex
        self.documentationURL = documentationURL
        self.supportedIntegrationTypes = supportedIntegrationTypes
        self.capabilities = capabilities
        self.requiredPermissions = requiredPermissions
        self.discoverySource = discoverySource
        self.isInstalledOnDevice = isInstalledOnDevice
        self.isUserRegistered = isUserRegistered
        self.keywords = keywords
        self.mcpServerTemplateURL = mcpServerTemplateURL
    }

    public var verifiedCapabilities: [AppCapability] {
        capabilities.filter(\.isVerifiedExecutable)
    }
}

/// Top-level JSON wrapper for extensible capability manifest files.
public struct AppManifestBundle: Codable, Sendable {
    public let schemaVersion: String
    public let updatedAt: String
    public let applications: [AppProfile]
}
