import SwiftUI

struct ContentView: View {
    @State private var items: [OutboxItem] = []
    @State private var modelAvailable = false

    var body: some View {
        NavigationStack {
            List {
                Section("Status") {
                    Label(
                        modelAvailable ? "Apple Intelligence model ready" : "Model NOT available",
                        systemImage: modelAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(modelAvailable ? .green : .orange)

                    if !modelAvailable {
                        Text("Check: Settings \u{2192} Apple Intelligence is ON, and your iPhone supports Apple Intelligence (iPhone 15 Pro or newer). The model may take a few minutes to download the first time.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Replies saved from notifications") {
                    if items.isEmpty {
                        Text("Nothing yet. Once the automation is set up, long-press a NotifierAI notification and use Quick Reply \u{2014} your replies land here.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(items) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.appName).font(.headline)
                                Text(item.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text("You replied: \u{201C}\(item.reply)\u{201D}")
                                    .font(.subheadline)
                                Text(item.date, style: .time)
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("NotifierAI")
            .onReceive(NotificationCenter.default.publisher(for: .outboxDidChange)) { _ in
                items = OutboxStore.load()
            }
            .task {
                modelAvailable = Summarizer.shared.isModelAvailable
                items = OutboxStore.load()
            }
        }
    }
}
