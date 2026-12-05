# Application Capability Manifests

NotifierAI loads its baseline application catalogue from [`DefaultAppManifests.json`](../NotifierAI/Resources/DefaultAppManifests.json). The architecture is strictly data-driven so new apps can be added without modifying Swift code.

## Manifest Schema

Top-level object (`AppManifestBundle`):
- `schemaVersion`: Semantic schema string (e.g. `"1.0.0"`).
- `updatedAt`: ISO date string.
- `applications`: Array of `AppProfile` objects.

### `AppProfile` Fields

| Field | Type | Description |
| :--- | :--- | :--- |
| `id` | `String` | Unique identifier (e.g. `"apple.calendar"`, `"app.notion"`). |
| `name` | `String` | Display name shown in App Directory. |
| `bundleIdentifier` | `String?` | Reference iOS bundle ID (informational; cannot be enumerated via public APIs). |
| `urlScheme` | `String?` | Deep-link scheme (e.g. `"notion://"`). Probed only if listed in `Info.plist` `LSApplicationQueriesSchemes`. |
| `category` | `AppCategory` | One of the 11 standard categories. |
| `summary` | `String` | Plain description of the app and how it integrates. |
| `iconSymbol` | `String` | SF Symbol name. |
| `documentationURL` | `String?` | Optional link to official developer/MCP docs. |
| `supportedIntegrationTypes` | `[IntegrationType]` | Supported mechanisms (`MCP Server`, `REST API`, `App Intents`, `Shortcuts`, `URL Scheme`, `Native iOS Framework`, `Manual`). |
| `capabilities` | `[AppCapability]` | Verified capabilities attached directly to the manifest. |
| `requiredPermissions` | `[PermissionScope]` | iOS scopes required before execution (`Calendar`, `Reminders`, `Contacts`, `Notifications`). |
| `discoverySource` | `DiscoverySource` | How the entry is discovered (`iOS System Framework`, `URL Scheme Probe`, `Capability Manifest`, `MCP Server`, `Manual Registration`). |
| `keywords` | `[String]` | Keywords used for directory search and notification matching. |

## Strict Verification Rule

`AppCapability.isVerifiedExecutable` must only be `true` when there is a real, working handler behind `actionIdentifier` (`native.*`, `url.*`, `shortcuts.run`, `rest.get`, or a connected `mcp.tool.<serverUUID>.<toolName>`). Never mark speculative actions as supported.
