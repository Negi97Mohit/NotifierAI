import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Clean input sheet for analyzing real messages, emails, or alert text on-device
/// and optionally scheduling a local iOS notification.
public struct NotificationSimulatorSheet: View {
    @Bindable var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var sourceAppName = ""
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
                    Button {
                        pasteFromClipboard()
                    } label: {
                        Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                            .font(.subheadline.weight(.medium))
                    }
                } footer: {
                    Text("Paste an email, SMS, order update, or flight confirmation to extract dates, amounts, tracking codes, and matching actions on-device.")
                }

                Section("Message or Alert Details") {
                    TextField("Source App (e.g. Gmail, Slack, Amazon)", text: $sourceAppName)
                    TextField("Subject or Title", text: $title)
                    TextField("Message Text", text: $bodyText, axis: .vertical)
                        .lineLimit(4...8)
                }

                if container.permissionManager.notificationsState == .authorized {
                    Section {
                        Toggle("Also deliver as iOS notification (2s)", isOn: $alsoPostLocalUNNotification)
                    }
                }

                if let statusBanner {
                    Section {
                        Text(statusBanner)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Analyze Alert")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Analyze") {
                        Task { await runIngestion() }
                    }
                    .disabled(bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                              title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func pasteFromClipboard() {
        #if canImport(UIKit)
        if let raw = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let lines = raw.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if title.isEmpty, let first = lines.first, lines.count > 1, first.count < 80 {
                title = first
                bodyText = lines.dropFirst().joined(separator: "\n")
            } else {
                bodyText = raw
                if title.isEmpty {
                    title = "Pasted Message"
                }
            }
            statusBanner = nil
        } else {
            statusBanner = "Clipboard is empty or contains non-text content."
        }
        #endif
    }

    private func runIngestion() async {
        let effectiveTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Alert Analysis"
            : title.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBody = bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? effectiveTitle
            : bodyText.trimmingCharacters(in: .whitespacesAndNewlines)

        let record = await container.intelligenceEngine.ingestAndAnalyze(
            sourceAppName: sourceAppName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Pasted Text" : sourceAppName,
            title: effectiveTitle,
            body: effectiveBody,
            sourceKind: .userPaste
        )

        if alsoPostLocalUNNotification {
            do {
                try await container.notificationManager.scheduleLocalPreviewNotification(
                    title: "[\(record.sourceAppName)] \(record.title)",
                    body: record.body,
                    delaySeconds: 2
                )
                dismiss()
            } catch {
                statusBanner = "Analyzed locally. Notification error: \(error.localizedDescription)"
            }
        } else {
            dismiss()
        }
    }
}
