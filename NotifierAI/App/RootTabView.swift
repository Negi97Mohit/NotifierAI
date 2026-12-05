import SwiftUI

public enum PrimaryTab: Hashable {
    case home
    case directory
    case mcp
    case activity
    case settings
}

public struct RootTabView: View {
    @Bindable var container: AppContainer
    @State private var selectedTab: PrimaryTab = .home

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(container: container, selectedTab: $selectedTab)
                .tabItem {
                    Label("Home", systemImage: "house")
                }
                .tag(PrimaryTab.home)

            AppDirectoryView(container: container)
                .tabItem {
                    Label("Directory", systemImage: "square.grid.2x2")
                }
                .tag(PrimaryTab.directory)

            MCPConnectionsView(container: container)
                .tabItem {
                    Label("MCP", systemImage: "network")
                }
                .tag(PrimaryTab.mcp)

            ActivityView(container: container)
                .tabItem {
                    Label("Activity", systemImage: "clock.arrow.circlepath")
                }
                .tag(PrimaryTab.activity)

            SettingsView(container: container)
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(PrimaryTab.settings)
        }
    }
}
