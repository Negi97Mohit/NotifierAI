import SwiftUI

public enum PrimaryTab: Hashable, Sendable {
    case home
    case directory
    case mcp
    case activity
    case settings
}

public struct RootTabView: View {
    @Bindable var container: AppContainer
    @State private var selectedTab: PrimaryTab = .home
    @State private var showingOnboarding = false

    public init(container: AppContainer) {
        self.container = container
    }

    private let tabItems: [FloatingTabItem] = [
        FloatingTabItem(id: .home, title: "Home", systemImage: "house", selectedSystemImage: "house.fill"),
        FloatingTabItem(id: .directory, title: "Apps", systemImage: "square.grid.2x2", selectedSystemImage: "square.grid.2x2.fill"),
        FloatingTabItem(id: .mcp, title: "MCP", systemImage: "network"),
        FloatingTabItem(id: .activity, title: "Activity", systemImage: "clock.arrow.circlepath"),
        FloatingTabItem(id: .settings, title: "Settings", systemImage: "gearshape", selectedSystemImage: "gearshape.fill")
    ]

    public var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeView(container: container, selectedTab: $selectedTab)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(PrimaryTab.home)

                AppDirectoryView(container: container)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(PrimaryTab.directory)

                MCPConnectionsView(container: container)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(PrimaryTab.mcp)

                ActivityView(container: container)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(PrimaryTab.activity)

                SettingsView(container: container)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(PrimaryTab.settings)
            }

            FloatingTabBar(selectedTab: $selectedTab, items: tabItems)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onAppear {
            if !container.permissionManager.hasCompletedOnboarding &&
                ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                showingOnboarding = true
            }
        }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingView(container: container) {
                showingOnboarding = false
            }
        }
    }
}
