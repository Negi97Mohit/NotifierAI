import SwiftUI

/// Compact pill badge used for connection states, permission indicators, and integration types.
public struct StatusPill: View {
    public let title: String
    public let color: Color
    public var systemImage: String? = nil

    public init(title: String, color: Color, systemImage: String? = nil) {
        self.title = title
        self.color = color
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(title)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(color)
        .background(color.opacity(0.12), in: Capsule())
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }
}

/// Renders real App Store artwork when available, or a brand-tinted iOS icon badge.
public struct AppProfileIcon: View {
    public let artworkURL: String?
    public let systemImage: String
    public let tint: Color
    public var size: CGFloat = 38

    public init(artworkURL: String?, systemImage: String, tint: Color = .accentColor, size: CGFloat = 38) {
        self.artworkURL = artworkURL
        self.systemImage = systemImage
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        if let raw = artworkURL, let url = URL(string: raw), !raw.isEmpty {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                default:
                    AppSymbolBadge(systemImage: systemImage, tint: tint, size: size)
                }
            }
            .frame(width: size, height: size)
        } else {
            AppSymbolBadge(systemImage: systemImage, tint: tint, size: size)
        }
    }
}

/// Clean icon container matching Apple Settings and Spotlight aesthetics.
public struct AppSymbolBadge: View {
    public let systemImage: String
    public let tint: Color
    public var size: CGFloat = 38

    public init(systemImage: String, tint: Color = .accentColor, size: CGFloat = 38) {
        self.systemImage = systemImage
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Consistent key-value metric cell for Home and diagnostics summaries.
public struct MetricTile: View {
    public let title: String
    public let value: String
    public let systemImage: String
    public let tint: Color

    public init(title: String, value: String, systemImage: String, tint: Color = .accentColor) {
        self.title = title
        self.value = value
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Spacer()
            }
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(NotifierTheme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NotifierTheme.Colors.surface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Transparent callout explaining iOS platform constraints without hiding limitations.
public struct PlatformNoticeBanner: View {
    public let title: String
    public let message: String
    public var systemImage: String = "info.circle"

    public init(title: String, message: String, systemImage: String = "info.circle") {
        self.title = title
        self.message = message
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(NotifierTheme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NotifierTheme.Colors.surface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.md, style: .continuous))
    }
}
