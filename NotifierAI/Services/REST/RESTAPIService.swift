import Foundation

public struct RESTExecutionResponse: Sendable {
    public let statusCode: Int
    public let endpointURL: String
    public let method: HTTPMethodKind
    public let prettyBody: String
    public let extractedFields: [ResponseKeyValue]
    public let isSuccess: Bool
}

public enum RESTServiceError: LocalizedError, Sendable {
    case invalidURL(String)
    case transportError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let raw):
            return "Invalid REST endpoint URL: \(raw)"
        case .transportError(let message):
            return "HTTP request failed: \(message)"
        }
    }
}

/// Authenticated HTTP REST client supporting GET/POST/PUT/PATCH/DELETE,
/// Keychain credential injection, `{{param}}` URL/body templating, and JSON extraction.
public final class RESTAPIService: @unchecked Sendable {
    private let session: URLSession
    private let keychain: KeychainStore

    public init(session: URLSession = .shared, keychain: KeychainStore = .shared) {
        self.session = session
        self.keychain = keychain
    }

    public func execute(
        endpointTemplate: String,
        config: RESTEndpointConfig,
        authRequirement: AuthRequirement,
        parameters: [String: String]
    ) async throws -> RESTExecutionResponse {
        let renderedURLString = Self.substituteTemplate(endpointTemplate, parameters: parameters, percentEncode: true)
        guard let url = URL(string: renderedURLString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw RESTServiceError.invalidURL(renderedURLString)
        }

        var request = URLRequest(url: url)
        request.httpMethod = config.method.rawValue
        request.timeoutInterval = 20

        // Apply configured headers
        for (header, value) in config.headers {
            request.setValue(Self.substituteTemplate(value, parameters: parameters, percentEncode: false), forHTTPHeaderField: header)
        }

        // Inject Keychain credential when configured
        if authRequirement != .none,
           let accountID = config.keychainAccountID,
           let secret = keychain.read(account: accountID),
           !secret.isEmpty {
            let headerName = config.authHeaderName.isEmpty ? "Authorization" : config.authHeaderName
            if authRequirement == .bearerToken && !secret.lowercased().hasPrefix("bearer ") {
                request.setValue("Bearer \(secret)", forHTTPHeaderField: headerName)
            } else {
                request.setValue(secret, forHTTPHeaderField: headerName)
            }
        }

        // Apply request body for write methods
        if config.method != .get, let bodyTemplate = config.bodyTemplate, !bodyTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let renderedBody = Self.substituteTemplate(bodyTemplate, parameters: parameters, percentEncode: false)
            request.httpBody = renderedBody.data(using: .utf8)
            if request.value(forHTTPHeaderField: "Content-Type") == nil {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw RESTServiceError.transportError(error.localizedDescription)
        }

        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        let isSuccess = (200..<300).contains(statusCode)
        let (prettyBody, fields) = Self.formatResponseData(data)

        return RESTExecutionResponse(
            statusCode: statusCode,
            endpointURL: url.absoluteString,
            method: config.method,
            prettyBody: prettyBody,
            extractedFields: fields,
            isSuccess: isSuccess
        )
    }

    public static func substituteTemplate(
        _ template: String,
        parameters: [String: String],
        percentEncode: Bool
    ) -> String {
        var output = template
        for (key, value) in parameters {
            let token = "{{\(key)}}"
            let replacement: String
            if percentEncode {
                replacement = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
            } else {
                replacement = value
            }
            output = output.replacingOccurrences(of: token, with: replacement)
        }
        return output
    }

    public static func formatResponseData(_ data: Data) -> (prettyBody: String, fields: [ResponseKeyValue]) {
        guard !data.isEmpty else {
            return ("(Empty response body)", [])
        }
        if let jsonObject = try? JSONSerialization.jsonObject(with: data),
           let prettyData = try? JSONSerialization.data(withJSONObject: jsonObject, options: [.prettyPrinted, .sortedKeys]),
           let prettyString = String(data: prettyData, encoding: .utf8) {
            let fields = extractSummaryFields(from: jsonObject)
            return (prettyString, fields)
        }
        let raw = String(data: data.prefix(4000), encoding: .utf8) ?? "(Binary response: \(data.count) bytes)"
        return (raw, [])
    }

    public static func extractSummaryFields(from jsonObject: Any, prefix: String = "", limit: Int = 12) -> [ResponseKeyValue] {
        var items: [ResponseKeyValue] = []

        func walk(_ node: Any, path: String) {
            guard items.count < limit else { return }
            if let dict = node as? [String: Any] {
                for key in dict.keys.sorted() {
                    guard items.count < limit else { break }
                    let childPath = path.isEmpty ? key : "\(path).\(key)"
                    walk(dict[key] as Any, path: childPath)
                }
            } else if let array = node as? [Any] {
                if !path.isEmpty {
                    items.append(ResponseKeyValue(key: path, value: "\(array.count) item(s)"))
                }
                if let first = array.first, items.count < limit {
                    walk(first, path: path.isEmpty ? "[0]" : "\(path)[0]")
                }
            } else if let str = node as? String {
                if !path.isEmpty && !str.isEmpty {
                    items.append(ResponseKeyValue(key: path, value: str))
                }
            } else if let num = node as? NSNumber {
                if !path.isEmpty {
                    if CFGetTypeID(num) == CFBooleanGetTypeID() {
                        items.append(ResponseKeyValue(key: path, value: num.boolValue ? "true" : "false"))
                    } else {
                        items.append(ResponseKeyValue(key: path, value: num.stringValue))
                    }
                }
            }
        }

        walk(jsonObject, path: prefix)
        return items
    }
}
