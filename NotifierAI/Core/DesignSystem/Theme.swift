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

    var shortLabel: String {
        switch self {
        case .connected: return "Connected"
        case .available: return "Ready"
        case .disconnected: return "Offline"
        case .requiresPermission: return "Permission"
        case .requiresConfiguration: return "Setup"
        case .unavailable: return "Unavailable"
        case .error: return "Error"
        }
    }
}

public extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let int = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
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
