import Foundation

/// Structured result returned from Apple's public iTunes Search / Lookup API.
/// Used as a legitimate alternative discovery path for apps outside the 50-scheme `LSApplicationQueriesSchemes` limit.
public struct AppStoreSearchResult: Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let bundleIdentifier: String
    public let sellerName: String
    public let primaryGenre: String
    public let summary: String
    public let storeURL: String
    public let artworkURL: String?

    public var mappedCategory: AppCategory {
        let lower = primaryGenre.lowercased()
        if lower.contains("social") { return .socialMedia }
        if lower.contains("finance") || lower.contains("business") { return .finance }
        if lower.contains("food") || lower.contains("drink") { return .foodAndDelivery }
        if lower.contains("travel") || lower.contains("navigation") { return .travel }
        if lower.contains("shopping") { return .shopping }
        if lower.contains("productivity") || lower.contains("developer") { return .productivity }
        if lower.contains("health") || lower.contains("fitness") || lower.contains("medical") { return .healthAndFitness }
        if lower.contains("entertainment") || lower.contains("music") || lower.contains("photo") || lower.contains("video") { return .entertainment }
        if lower.contains("utilities") { return .utilities }
        if lower.contains("communication") || lower.contains("messaging") { return .communication }
        return .other
    }

    /// Generates a conservative candidate URL scheme suggestion (user can verify or edit).
    public var suggestedScheme: String {
        let cleaned = name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .joined()
        return cleaned.isEmpty ? "" : "\(cleaned)://"
    }
}

public enum AppStoreLookupError: LocalizedError, Sendable {
    case invalidQuery
    case networkFailure(String)
    case decodingFailure

    public var errorDescription: String? {
        switch self {
        case .invalidQuery:
            return "Enter an app name or App Store URL (apps.apple.com)."
        case .networkFailure(let message):
            return "App Store lookup failed: \(message)"
        case .decodingFailure:
            return "Unable to parse Apple iTunes Search response."
        }
    }
}

/// Legitimate, zero-API-key Apple iTunes Search API client for discovering metadata
/// (bundle identifier, category, official listing) of any iOS app.
public final class AppStoreLookupService: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func search(query rawQuery: String, limit: Int = 10) async throws -> [AppStoreSearchResult] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AppStoreLookupError.invalidQuery
        }

        let url: URL
        if let appID = Self.extractAppStoreID(from: trimmed) {
            var components = URLComponents(string: "https://itunes.apple.com/lookup")!
            components.queryItems = [
                URLQueryItem(name: "id", value: appID),
                URLQueryItem(name: "entity", value: "software")
            ]
            url = components.url!
        } else {
            var components = URLComponents(string: "https://itunes.apple.com/search")!
            components.queryItems = [
                URLQueryItem(name: "term", value: trimmed),
                URLQueryItem(name: "entity", value: "software"),
                URLQueryItem(name: "limit", value: "\(max(1, min(limit, 25)))")
            ]
            url = components.url!
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("NotifierAI/1.0 (iOS)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AppStoreLookupError.networkFailure(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AppStoreLookupError.networkFailure("HTTP \(http.statusCode)")
        }

        return try Self.parseITunesResponse(data: data)
    }

    public static func parseITunesResponse(data: Data) throws -> [AppStoreSearchResult] {
        let decoded: ITunesSearchEnvelope
        do {
            decoded = try JSONDecoder().decode(ITunesSearchEnvelope.self, from: data)
        } catch {
            throw AppStoreLookupError.decodingFailure
        }

        return decoded.results.compactMap { item in
            guard let trackID = item.trackId,
                  let name = item.trackName,
                  let bundleID = item.bundleId else {
                return nil
            }
            let summaryText = (item.description ?? "")
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let truncated = summaryText.count > 220
                ? String(summaryText.prefix(217)) + "..."
                : summaryText

            return AppStoreSearchResult(
                id: trackID,
                name: name,
                bundleIdentifier: bundleID,
                sellerName: item.sellerName ?? "App Store Publisher",
                primaryGenre: item.primaryGenreName ?? "Utilities",
                summary: truncated.isEmpty ? "Imported from App Store listing." : truncated,
                storeURL: item.trackViewUrl ?? "https://apps.apple.com/app/id\(trackID)",
                artworkURL: item.artworkUrl100
            )
        }
    }

    public static func extractAppStoreID(from input: String) -> String? {
        guard input.lowercased().contains("apps.apple.com") || input.lowercased().hasPrefix("id") else {
            return nil
        }
        let pattern = #"id(\d{5,12})"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        guard let match = regex.firstMatch(in: input, options: [], range: range),
              let idRange = Range(match.range(at: 1), in: input) else {
            return nil
        }
        return String(input[idRange])
    }
}

private struct ITunesSearchEnvelope: Decodable {
    let results: [ITunesSoftwareRecord]
}

private struct ITunesSoftwareRecord: Decodable {
    let trackId: Int?
    let trackName: String?
    let bundleId: String?
    let sellerName: String?
    let primaryGenreName: String?
    let description: String?
    let trackViewUrl: String?
    let artworkUrl100: String?
}
