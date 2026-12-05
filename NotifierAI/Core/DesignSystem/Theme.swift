import SwiftUI

/// Minimalist, Apple-native design tokens that respect Light/Dark mode and Dynamic Type.
public enum NotifierTheme {
    public enum Spacing {
        public static let xs: CGFloat = 4
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let lg: CGFloat = 16
        public static let xl: CGFloat = 24
    }

    public enum Radius {
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let lg: CGFloat = 16
    }

    public enum Colors {
        public static let surface = Color(.secondarySystemGroupedBackground)
        public static let groupedBackground = Color(.systemGroupedBackground)
        public static let elevatedSurface = Color(.tertiarySystemGroupedBackground)
        public static let separator = Color(.separator)

        public static let connected = Color.green
        public static let available = Color.blue
        public static let warning = Color.orange
        public static let critical = Color.red
        public static let muted = Color.secondary
    }
}

public extension ConnectionStatus {
    var tintColor: Color {
        switch self {
        case .connected: return NotifierTheme.Colors.connected
        case .available: return NotifierTheme.Colors.available
        case .requiresPermission, .requiresConfiguration: return NotifierTheme.Colors.warning
        case .error: return NotifierTheme.Colors.critical
        case .disconnected, .unavailable: return NotifierTheme.Colors.muted
        }
    }
}

public extension ExecutionOutcomeStatus {
    var tintColor: Color {
        switch self {
        case .succeeded: return NotifierTheme.Colors.connected
        case .failed: return NotifierTheme.Colors.critical
        case .unsupported, .permissionDenied: return NotifierTheme.Colors.warning
        case .cancelled: return NotifierTheme.Colors.muted
        }
    }

    var systemImage: String {
        switch self {
        case .succeeded: return "checkmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .unsupported: return "slash.circle"
        case .permissionDenied: return "lock.shield"
        case .cancelled: return "minus.circle"
        }
    }
}
