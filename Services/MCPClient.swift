import Foundation

enum PlanError: LocalizedError {
    case message(String)
    case status(Int)
    case invalidResponse
    var errorDescription: String? {
        switch self {
        case .message(let text): text
        case .status(let code): "Plan returned HTTP \(code). Check the endpoint, API key and permissions."
        case .invalidResponse: "The server did not return a valid Plan MCP response."
        }
    }
}
final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Streamable HTTP client for Plan's 2025-11-25 MCP endpoint. No OpenAI credentials.
actor MCPClient {
    private let endpoint: URL
    private let key: String
    private let transport: URLSession
    private var sessionID: String?
    private var protocolVersion = "2025-11-25"
    private var ready = false
    private var names: Set<String> = []
    private var nextID = 0
    private var startup: Task<Void, Error>?

    init(endpoint: URL, key: String) {
        self.endpoint = endpoint
        self.key = key
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 35
        config.timeoutIntervalForResource = 90
        self.transport = URLSession(configuration: config, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }

    private func rpc(_ method: String, _ params: [String: Any] = [:], notification: Bool = false) async throws -> [String: Any] {
        nextID += 1
        let id = nextID
        var body: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": params]
        if !notification { body["id"] = id }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        if method != "initialize" { request.setValue(protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version") }
        if let sessionID { request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id") }
        let (bytes, response) = try await transport.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw PlanError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 404 { ready = false; sessionID = nil }
            throw PlanError.status(http.statusCode)
        }
        if let session = http.value(forHTTPHeaderField: "Mcp-Session-Id") { sessionID = session }
        if notification { return [:] }
        let type = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        var result: [String: Any]?
        if type.contains("text/event-stream") {
            var event: [String] = []
            for try await line in bytes.lines {
                if line.hasPrefix("data:") { event.append(String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)) }
                if line.isEmpty && !event.isEmpty {
                    let data = Data(event.joined(separator: "\n").utf8)
                    event = []
                    if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], object["id"] as? Int == id {
                        result = object
                        break
                    }
                }
            }
        } else {
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            result = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        }
        guard let result else { throw PlanError.invalidResponse }
        if let error = result["error"] as? [String: Any] {
            throw PlanError.message(error["message"] as? String ?? "MCP request failed.")
        }
        guard let value = result["result"] as? [String: Any] else { throw PlanError.invalidResponse }
        return value
    }

    private func initialize() async throws {
        guard !ready else { return }
        if let startup { return try await startup.value }
        let task = Task { try await self.performInitialize() }
        startup = task
        defer { startup = nil }
        try await task.value
    }

    private func performInitialize() async throws {
        guard !ready else { return }
        let result = try await rpc("initialize", ["protocolVersion": protocolVersion, "capabilities": [:] as [String: Any], "clientInfo": ["name": "Executive Queer", "version": "1.0.0"]])
        if let version = result["protocolVersion"] as? String { protocolVersion = version }
        _ = try await rpc("notifications/initialized", notification: true)
        var cursor: String?
        names = []
        repeat {
            let page = try await rpc("tools/list", cursor.map { ["cursor": $0] } ?? [:])
            let tools = page["tools"] as? [[String: Any]] ?? []
            names.formUnion(tools.compactMap { $0["name"] as? String })
            cursor = page["nextCursor"] as? String
        } while cursor != nil
        ready = true
    }

    func call<T: Decodable>(_ name: String, _ arguments: [String: Any] = [:], as type: T.Type = T.self) async throws -> T {
        try await initialize()
        let matches = names.filter { $0 == name || $0.hasSuffix("_" + name) }
        guard let actual = names.contains(name) ? name : (matches.count == 1 ? matches.first : nil) else {
            throw PlanError.message("Your Plan server does not expose \(name). Check API key permissions.")
        }
        let result = try await rpc("tools/call", ["name": actual, "arguments": arguments])
        let text = (result["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined(separator: "\n")
        if result["isError"] as? Bool == true { throw PlanError.message(text ?? "Plan rejected this action.") }
        let envelope: Any
        if let structured = result["structuredContent"] { envelope = structured }
        else if let text, let data = text.data(using: .utf8) { envelope = try JSONSerialization.jsonObject(with: data) }
        else { throw PlanError.invalidResponse }
        if let object = envelope as? [String: Any], object["ok"] as? Bool == false {
            let error = object["error"] as? [String: Any]
            throw PlanError.message(error?["message"] as? String ?? "Plan rejected this action.")
        }
        let payload = (envelope as? [String: Any])?["data"] ?? envelope
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: payload, options: [.fragmentsAllowed]))
    }

    /// Use when an operation has a response shape irrelevant to the caller.
    func perform(_ name: String, _ arguments: [String: Any]) async throws {
        let _: IgnoredPayload = try await call(name, arguments)
    }
}
private struct IgnoredPayload: Decodable { init(from decoder: Decoder) throws {} }
