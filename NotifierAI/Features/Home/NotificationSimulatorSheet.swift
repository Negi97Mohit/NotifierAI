import SwiftUI

public struct NotificationSimulatorSheet: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var sourceAppName = "Uber Eats"
    @State private var title = ""
    @State private var bodyText = ""
    @State private var alsoPostLocalUNNotification = false
    @State private var statusBanner: String?

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    PlatformNoticeBanner(
                        title: "Local Simulation & Ingestion",
                        message: "iOS isolates notifications per app. Use these realistic presets or enter custom text to test entity extraction, classification, and capability suggestions offline without Claude.",
                        systemImage: "waveform.path.ecg"
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section("Sample Presets") {
                    ForEach(SampleNotificationTemplate.defaults) { sample in
                        Button {
                            sourceAppName = sample.sourceAppName
                            title = sample.title
                            bodyText = sample.body
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sample.label)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text("\(sample.sourceAppName) — \(sample.title)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Notification Content") {
                    TextField("Source App Name (e.g. Flighty, Revolut)", text: $sourceAppName)
                    TextField("Title", text: $title)
                    TextField("Notification Body", text: $bodyText, axis: .vertical)
                        .lineLimit(3...6)

                    Toggle("Also schedule iOS banner alert (2s)", isOn: $alsoPostLocalUNNotification)
                }

                if let statusBanner {
                    Section("Result") {
                        Text(statusBanner)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Notification Simulator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Analyze") {
                        Task {
                            await runIngestion()
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func runIngestion() async {
        let record = await container.intelligenceEngine.ingestAndAnalyze(
            sourceAppName: sourceAppName.isEmpty ? "Unknown App" : sourceAppName,
            title: title,
            body: bodyText,
            sourceKind: .simulator
        )

        if alsoPostLocalUNNotification {
            do {
                try await container.notificationManager.scheduleLocalPreviewNotification(
                    title: "[\(record.sourceAppName)] \(record.title)",
                    body: record.body,
                    delaySeconds: 2
                )
                statusBanner = "Analyzed locally and scheduled iOS notification banner."
            } catch {
                statusBanner = "Analyzed locally. Banner error: \(error.localizedDescription)"
            }
        } else {
            dismiss()
        }
    }
}
