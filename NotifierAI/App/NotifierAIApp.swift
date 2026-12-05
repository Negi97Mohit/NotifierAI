import SwiftUI
import SwiftData

@main
struct NotifierAIApp: App {
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootTabView(container: container)
                .modelContainer(container.store.container)
                .task {
                    await container.bootstrap()
                }
        }
    }
}
