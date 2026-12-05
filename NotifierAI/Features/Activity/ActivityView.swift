import SwiftUI

public struct ActivityView: View {
    @Bindable var container: AppContainer
    @State private var selectedKind: ActivityKind? = nil
    @State private var selectedEntry: ActivityLogEntry?

    public init(container: AppContainer) {
        self.container = container
    }

    private var filteredEntries: [ActivityLogEntry] {
        container.actionEngine.activityLog.filter { entry in
            selectedKind == nil || entry.kind == selectedKind
        }
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip(title: "All", kind: nil)
                            ForEach(ActivityKind.allCases, id: \.self) { kind in
                                filterChip(title: kind.rawValue, kind: kind)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                }

                if filteredEntries.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "No Recorded Activity",
                            systemImage: "clock",
                            description: Text("Executed actions, MCP tool calls, native EventKit operations, and notification analyses appear here.")
                        )
                    }
                } else {
                    Section("History (\(filteredEntries.count))") {
                        ForEach(filteredEntries) { entry in
                            Button {
                                selectedEntry = entry
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: entry.status.systemImage)
                                        .foregroundStyle(entry.status.tintColor)
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(entry.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        HStack(spacing: 6) {
                                            StatusPill(title: entry.kind.rawValue, color: .secondary)
                                            Text(entry.timestamp, style: .relative)
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaPadding(.bottom, FloatingTabBar.reservedBottomPadding)
            .navigationTitle("Activity")
            .toolbar {
                if !container.actionEngine.activityLog.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Clear", role: .destructive) {
                            container.actionEngine.clearActivityLog()
                        }
                    }
                }
            }
            .sheet(item: $selectedEntry) { entry in
                NavigationStack {
                    List {
                        Section("Summary") {
                            LabeledContent("Type", value: entry.kind.rawValue)
                            LabeledContent("Status", value: entry.status.rawValue)
                            if let app = entry.appName {
                                LabeledContent("Target", value: app)
                            }
                            LabeledContent("Timestamp", value: entry.timestamp.formatted(date: .abbreviated, time: .standard))
                        }
                        Section("Details") {
                            Text(entry.detail)
                                .font(.system(.footnote, design: .monospaced))
                                .textSelection(.enabled)
                        }
                    }
                    .navigationTitle("Activity Detail")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
    }

    private func filterChip(title: String, kind: ActivityKind?) -> some View {
        let isSelected = selectedKind == kind
        return Button {
            selectedKind = kind
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(isSelected ? .white : .primary)
                .background(isSelected ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
