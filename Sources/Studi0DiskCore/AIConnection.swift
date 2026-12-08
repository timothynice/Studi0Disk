// Adapted from FeatherCore’s AIConnection and AIChatClient.
import Foundation

/// Device-local connection settings. Credentials and conversations are deliberately separate.
public struct AIConnection: Codable, Equatable, Sendable {
    public var useAPI = false
    public var baseURL = ""
    public var model = ""
    public init() {}

    public enum Failure: Error, LocalizedError {
        case address, model, response, tooLarge, http(Int)
        public var errorDescription: String? {
            switch self {
            case .address: return "Use an HTTPS API base URL, or HTTP on localhost. Leave credentials, query parameters and fragments out of the address."
            case .model: return "Enter the model identifier supplied by your service or local model server."
            case .response: return "The server did not return a text chat response. Check its OpenAI-compatible Chat Completions support and model."
            case .tooLarge: return "The model response exceeded the 8 MB limit."
            case .http(let status): return "The AI service returned HTTP \(status). Check your endpoint, model, API key and account balance."
            }
        }
    }

    public var endpoint: URL {
        get throws {
            guard var c = URLComponents(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let host = c.host?.lowercased(), !host.isEmpty,
                  c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
                  c.scheme == "https" || (c.scheme == "http" && Self.isLoopback(host)) else { throw Failure.address }
            c.path = c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            c.path = "/" + (c.path.isEmpty ? "v1" : c.path)
            if !c.path.hasSuffix("/chat/completions") { c.path += "/chat/completions" }
            guard let url = c.url else { throw Failure.address }
            return url
        }
    }

    public var isLocal: Bool { (try? endpoint.host).map(Self.isLoopback) ?? false }
    public static func isLoopback(_ host: String) -> Bool { ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host.lowercased()) }

    public func validate() throws {
        _ = try endpoint
        guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, model.count <= 200 else { throw Failure.model }
    }
}

public struct AIChatMessage: Encodable, Sendable {
    public var role: String
    public var content: String
    public var images: [String]
    public init(role: String, content: String, images: [String] = []) { self.role = role; self.content = content; self.images = images }
    public func encode(to encoder: Encoder) throws {
        enum Keys: String, CodingKey { case role, content }
        struct Part: Encodable {
            struct Image: Encodable { let url: String }
            let type: String
            var text: String?
            var image_url: Image?
        }
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(role, forKey: .role)
        if images.isEmpty { try c.encode(content, forKey: .content) }
        else {
            try c.encode([Part(type: "text", text: content)] + images.map { Part(type: "image_url", image_url: .init(url: $0)) }, forKey: .content)
        }
    }
}

/// No application service, cookies, automatic retries, or redirects. A redirect must never forward a credential
/// or conversation to a different server. Provider errors are not echoed: they can contain request secrets.
public final class AIChatClient: Sendable {
    private final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
    private let session: URLSession
    public init(configuration: URLSessionConfiguration = .ephemeral) {
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 180
        session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }
    deinit { session.invalidateAndCancel() }

    public func complete(connection: AIConnection, key: String?, messages: [AIChatMessage]) async throws -> String {
        try connection.validate()
        var request = URLRequest(url: try connection.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key, !key.isEmpty { request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
        struct Body: Encodable { let model: String; let messages: [AIChatMessage]; let stream = false }
        request.httpBody = try JSONEncoder().encode(Body(model: connection.model, messages: messages))
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { throw AIConnection.Failure.response }
        guard (200..<300).contains(response.statusCode) else { throw AIConnection.Failure.http(response.statusCode) }
        var data = Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard data.count < 8 * 1024 * 1024 else { throw AIConnection.Failure.tooLarge }
            data.append(byte)
        }
        struct Reply: Decodable {
            struct Choice: Decodable { struct Message: Decodable { var content: String? }; var message: Message }
            var choices: [Choice]
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
              let answer = reply.choices.first?.message.content, !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIConnection.Failure.response
        }
        return answer
    }
}
