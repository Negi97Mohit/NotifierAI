import Foundation
import Observation

/// Central dependency container wiring persistence, discovery, MCP, native frameworks,
/// notification intelligence, and the ActionEngine.
@MainActor
@Observable
public final class AppContainer {
    public let store: LocalStore
    public let keychain: KeychainStore
    public let permissionManager: PermissionManager
    public let discoveryService: AppDiscoveryService
    public let mcpClient: MCPClientService
    public let integrationRegistry: IntegrationRegistry
    public let calendarService: CalendarService
    public let remindersService: RemindersService
    public let contactsService: ContactsService
    public let shortcutsService: ShortcutsService
    public let notificationManager: NotificationManager
    public let intelligenceEngine: NotificationIntelligenceEngine
    public let restService: RESTAPIService
    public let appStoreLookup: AppStoreLookupService
    public let actionEngine: ActionEngine
    public let workflowEngine: WorkflowEngine
    public let claudeConfig: ClaudeConfigService

    public init(inMemory: Bool = false) {
        let store = LocalStore(inMemory: inMemory)
        let keychain = KeychainStore.shared
        let permissionManager = PermissionManager()
        let discoveryService = AppDiscoveryService(store: store)
        let mcpClient = MCPClientService(store: store, keychain: keychain, seedDemoIfEmpty: inMemory)
        let integrationRegistry = IntegrationRegistry(
            discoveryService: discoveryService,
            mcpClient: mcpClient,
            permissionManager: permissionManager,
            store: store,
            keychain: keychain
        )
        let calendarService = CalendarService(permissionManager: permissionManager)
        let remindersService = RemindersService(permissionManager: permissionManager)
        let contactsService = ContactsService(permissionManager: permissionManager)
        let shortcutsService = ShortcutsService()
        let restService = RESTAPIService(keychain: keychain)
        let appStoreLookup = AppStoreLookupService()
        let notificationManager = NotificationManager(permissionManager: permissionManager)
        let intelligenceEngine = NotificationIntelligenceEngine(
            store: store,
            discoveryService: discoveryService,
            integrationRegistry: integrationRegistry,
            provider: LocalRuleBasedProvider()
        )
        let actionEngine = ActionEngine(
            discoveryService: discoveryService,
            integrationRegistry: integrationRegistry,
            mcpClient: mcpClient,
            permissionManager: permissionManager,
            calendarService: calendarService,
            remindersService: remindersService,
            contactsService: contactsService,
            shortcutsService: shortcutsService,
            restService: restService,
            store: store
        )
        let workflowEngine = WorkflowEngine(
            store: store,
            actionEngine: actionEngine,
            integrationRegistry: integrationRegistry,
            discoveryService: discoveryService
        )
        let claudeConfig = ClaudeConfigService(keychain: keychain)

        self.store = store
        self.keychain = keychain
        self.permissionManager = permissionManager
        self.discoveryService = discoveryService
        self.mcpClient = mcpClient
        self.integrationRegistry = integrationRegistry
        self.calendarService = calendarService
        self.remindersService = remindersService
        self.contactsService = contactsService
        self.shortcutsService = shortcutsService
        self.restService = restService
        self.appStoreLookup = appStoreLookup
        self.notificationManager = notificationManager
        self.intelligenceEngine = intelligenceEngine
        self.actionEngine = actionEngine
        self.workflowEngine = workflowEngine
        self.claudeConfig = claudeConfig

        notificationManager.onNotificationAction = { [weak intelligenceEngine, weak remindersService] title, body, actionID in
            Task { @MainActor in
                if actionID == NotificationManager.createReminderActionID {
                    _ = try? await remindersService?.createReminder(title: title, notes: body)
                } else {
                    _ = await intelligenceEngine?.ingestAndAnalyze(
                        sourceAppName: "NotifierAI Local Alert",
                        title: title,
                        body: body,
                        sourceKind: .localNotification
                    )
                }
            }
        }
    }

    public func bootstrap() async {
        await mcpClient.connectAutoStartServers()
        integrationRegistry.rebuildRegistry()
        await intelligenceEngine.reanalyzeAll()
    }
}
