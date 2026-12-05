import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Bridge for invoking Apple Shortcuts (`shortcuts://`) and opening permitted URL schemes.
@MainActor
public final class ShortcutsService {
    public init() {}

    public func openURL(_ url: URL) async -> Bool {
        #if canImport(UIKit)
        return await UIApplication.shared.open(url)
        #else
        return false
        #endif
    }

    public func runShortcut(named name: String, input: String? = nil) async -> Bool {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        var items = [URLQueryItem(name: "name", value: name)]
        if let input, !input.isEmpty {
            items.append(URLQueryItem(name: "input", value: "text"))
            items.append(URLQueryItem(name: "text", value: input))
        }
        components.queryItems = items
        guard let url = components.url else { return false }
        return await openURL(url)
    }

    public func composeEmail(recipient: String?, subject: String?, body: String?) async -> Bool {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = recipient ?? ""
        var items: [URLQueryItem] = []
        if let subject, !subject.isEmpty {
            items.append(URLQueryItem(name: "subject", value: subject))
        }
        if let body, !body.isEmpty {
            items.append(URLQueryItem(name: "body", value: body))
        }
        if !items.isEmpty {
            components.queryItems = items
        }
        guard let url = components.url else { return false }
        return await openURL(url)
    }

    public func composeSMS(recipient: String?, body: String?) async -> Bool {
        var components = URLComponents()
        components.scheme = "sms"
        components.path = recipient ?? ""
        if let body, !body.isEmpty {
            components.queryItems = [URLQueryItem(name: "body", value: body)]
        }
        guard let url = components.url else { return false }
        return await openURL(url)
    }
}
