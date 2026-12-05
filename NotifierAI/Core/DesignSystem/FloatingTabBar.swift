import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct FloatingTabItem: Identifiable, Hashable, Sendable {
    public let id: PrimaryTab
    public let title: String
    public let systemImage: String
    public let selectedSystemImage: String

    public init(
        id: PrimaryTab,
        title: String,
        systemImage: String,
        selectedSystemImage: String? = nil
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.selectedSystemImage = selectedSystemImage ?? systemImage
    }
}

/// Minimalist, adaptive floating capsule tab bar anchored cleanly above the bottom safe area.
public struct FloatingTabBar: View {
    public static let reservedBottomPadding: CGFloat = 86

    @Binding public var selectedTab: PrimaryTab
    public let items: [FloatingTabItem]

    @Namespace private var selectionNamespace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    public init(selectedTab: Binding<PrimaryTab>, items: [FloatingTabItem]) {
        self._selectedTab = selectedTab
        self.items = items
    }

    private var isCompactHeight: Bool {
        verticalSizeClass == .compact
    }

    private var showsLabels: Bool {
        !dynamicTypeSize.isAccessibilitySize && !isCompactHeight
    }

    public var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = selectedTab == item.id
                Button {
                    guard selectedTab != item.id else { return }
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedTab = item.id
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: isSelected ? item.selectedSystemImage : item.systemImage)
                            .font(.system(size: isCompactHeight ? 16 : 17, weight: isSelected ? .semibold : .regular))
                            .symbolVariant(isSelected ? .fill : .none)

                        if showsLabels {
                            Text(item.title)
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, isCompactHeight ? 8 : 9)
                    .padding(.horizontal, 4)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.accentColor.opacity(0.14))
                                .matchedGeometryEffect(id: "FloatingTabSelection", in: selectionNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: 460)
        .background {
            Capsule()
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 8)
        }
        .overlay {
            Capsule()
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, isCompactHeight ? 6 : 8)
    }
}
