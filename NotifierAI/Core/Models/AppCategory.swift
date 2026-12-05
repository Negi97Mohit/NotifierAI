import Foundation

/// Standardised application categories used across App Directory,
/// discovery, and notification classification.
public enum AppCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case communication = "Communication"
    case finance = "Finance"
    case shopping = "Shopping"
    case foodAndDelivery = "Food and Delivery"
    case travel = "Travel"
    case productivity = "Productivity"
    case socialMedia = "Social Media"
    case entertainment = "Entertainment"
    case utilities = "Utilities"
    case healthAndFitness = "Health and Fitness"
    case other = "Other"

    public var id: String { rawValue }

    /// SF Symbol representing this category across the Apple-native UI.
    public var systemImage: String {
        switch self {
        case .communication: return "bubble.left.and.bubble.right"
        case .finance: return "creditcard"
        case .shopping: return "bag"
        case .foodAndDelivery: return "takeoutbag.and.cup.and.straw"
        case .travel: return "airplane"
        case .productivity: return "checkmark.circle"
        case .socialMedia: return "person.2"
        case .entertainment: return "play.rectangle"
        case .utilities: return "wrench.and.screwdriver"
        case .healthAndFitness: return "heart"
        case .other: return "square.grid.2x2"
        }
    }
}
