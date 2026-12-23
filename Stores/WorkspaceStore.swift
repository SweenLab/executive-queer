import Foundation
import Observation
import SwiftUI

@MainActor @Observable
final class WorkspaceStore {
    private(set) var cache = WorkspaceCache()
    private(set) var connected = false
    private(set) var refreshing = false
    private(set) var sending = false
    var message: String?
    var selectedProject: String?
    var pendingCapture = false
    private var client: MCPClient?
    private let file: URL

    init() {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        file = base.appendingPathComponent("ExecutiveQueer", isDirectory: true).appendingPathComponent("workspace.json")
        if let data = try? Data(contentsOf: file), let snapshot = try? JSONDecoder().decode(WorkspaceCache.self, from: data) { cache = snapshot }
        for index in cache.drafts.indices where cache.drafts[index].state == .sending { cache.drafts[index].state = .uncertain }
        selectedProject = cache.setups.first?.project.route
        if let url = URL(string: cache.server), let key = Credentials.get(cache.server), !key.isEmpty {
            client = MCPClient(endpoint: url, key: key)
        }
    }

    var projects: [PlanProjectSetup] { cache.setups }
    var allIssues: [PlanIssue] { cache.issues.values.flatMap { $0 } }
    var inbox: [CaptureDraft] { cache.drafts.filter { $0.state != .synced }.sorted { $0.created > $1.created } }
    var configured: Bool { !cache.server.isEmpty && client != nil }
    func project(for route: String?) -> PlanProjectSetup? { projects.first { $0.project.route == route || $0.project.key == route } }
    func project(for issue: PlanIssue) -> PlanProjectSetup? { projects.first { cache.issues[$0.project.route]?.contains(where: { $0.id == issue.id }) == true } }
    func issues(for route: String?) -> [PlanIssue] {
        if let setup = project(for: route) { return cache.issues[setup.project.route] ?? [] }
        return allIssues
    }

    @discardableResult private func persist() -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoded = try JSONEncoder().encode(cache)
            try encoded.write(to: file, options: .atomic)
            return true
        } catch {
            message = "Couldn't save local data: \(error.localizedDescription)"
            return false
        }
    }
    private func log(_ title: String, _ detail: String) {
        cache.events.insert(LocalEvent(title: title, detail: detail), at: 0)
        if cache.events.count > 200 { cache.events = Array(cache.events.prefix(200)) }
        persist()
    }
    func importCaptures() {
        for (url, text) in CaptureStaging.incoming() {
            if let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
               cache.drafts.contains(where: { $0.id == id }) {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            var draft = CaptureDraft(text: text)
            if let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) { draft.id = id }
            cache.drafts.append(draft)
            if persist() { try? FileManager.default.removeItem(at: url) }
        }
    }

    func configure(endpoint: String, key: String) async {
        guard !refreshing, !sending else { message = "Wait for the current sync to finish."; return }
        let value = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: value), let host = parts.host, !host.isEmpty,
              parts.scheme?.lowercased() == "https", parts.user == nil, parts.password == nil, parts.query == nil,
              parts.fragment == nil, let url = parts.url, !parts.path.isEmpty else {
            message = "Enter your full HTTPS MCP endpoint (for example, https://plan.example.com/api/mcp)."
            return
        }
        let secret = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !secret.isEmpty else { message = "Enter a Plan API key."; return }
        do {
            try Credentials.set(secret, endpoint: value)
            if value != cache.server {
                if !cache.server.isEmpty { Credentials.remove(cache.server) }
                // Never carry server IDs or queued writes to an unrelated endpoint.
                cache.setups = []; cache.issues = [:]; cache.lastSync = nil; cache.events = []
                for index in cache.drafts.indices where cache.drafts[index].state != .synced {
                    cache.drafts[index].projectKey = nil; cache.drafts[index].columnId = nil
                    cache.drafts[index].state = .draft
                }
                cache.drafts.removeAll { $0.state == .synced }
                selectedProject = nil
            }
            cache.server = value
            client = MCPClient(endpoint: url, key: secret)
            connected = false
            persist()
            await refresh()
        } catch { message = error.localizedDescription }
    }
    func disconnect() {
        guard !refreshing, !sending else { return }
        Credentials.remove(cache.server)
        client = nil; connected = false
        cache.server = ""; cache.setups = []; cache.issues = [:]; cache.lastSync = nil; cache.events = []
        cache.drafts.removeAll { $0.state == .synced }
        for index in cache.drafts.indices {
            cache.drafts[index].state = .draft; cache.drafts[index].projectKey = nil; cache.drafts[index].columnId = nil
        }
        selectedProject = nil
        persist()
    }
    func refresh() async {
        importCaptures()
        guard let client, !refreshing, !sending else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let remote: [PlanProject] = try await client.call("list_projects")
            var setups: [PlanProjectSetup] = []
            var issueMap: [String: [PlanIssue]] = [:]
            for project in remote where project.archivedAt == nil && project.mcpEnabled != false {
                let setup: PlanProjectSetup = try await client.call("get_project", ["projectKey": project.route])
                let items: [PlanIssue] = try await client.call("list_issues", ["projectKey": setup.project.route, "view": "full", "limit": 500, "sort": "position"])
                setups.append(setup)
                issueMap[setup.project.route] = items
            }
            let preceding = cache.issues.values.flatMap { $0 }
            let previousColumns = Dictionary(cache.setups.flatMap { $0.columns }.map { ($0.id, $0.stateType) }, uniquingKeysWith: { first, _ in first })
            let newColumns = Dictionary(setups.flatMap { $0.columns }.map { ($0.id, $0.stateType) }, uniquingKeysWith: { first, _ in first })
            let previous = Dictionary(preceding.map { ($0.id, $0.columnId) }, uniquingKeysWith: { first, _ in first })
            if TaskNotifications.enabled, cache.lastSync != nil {
                for issue in issueMap.values.flatMap({ $0 }) {
                    if let old = previous[issue.id], previousColumns[old] != "completed", newColumns[issue.columnId] == "completed" {
                        await TaskNotifications.reportCompletion(title: issue.title, identifier: issue.identifier)
                    }
                }
            }
            cache.setups = setups; cache.issues = issueMap; cache.lastSync = Date()
            if project(for: selectedProject) == nil { selectedProject = setups.first?.project.route }
            connected = true
            persist()
        } catch {
            connected = false
            message = error.localizedDescription
        }
    }
    func saveDraft(_ text: String) -> CaptureDraft? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let draft = CaptureDraft(text: trimmed)
        cache.drafts.append(draft)
        guard persist() else { cache.drafts.removeAll { $0.id == draft.id }; return nil }
        log("Captured idea", draft.title)
        return draft
    }
    func editDraft(_ id: UUID, text: String) {
        guard let index = cache.drafts.firstIndex(where: { $0.id == id }), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, cache.drafts[index].state == .draft else { return }
        cache.drafts[index].text = text
        persist()
    }
    func discardDraft(_ id: UUID) { cache.drafts.removeAll { $0.id == id && $0.state != .sending }; persist() }
    func queue(_ id: UUID, project: String, column: Int) async {
        guard let setup = self.project(for: project), setup.columns.contains(where: { $0.id == column }),
              let index = cache.drafts.firstIndex(where: { $0.id == id }),
              cache.drafts[index].state == .draft || cache.drafts[index].state == .queued else { return }
        cache.drafts[index].projectKey = setup.project.route
        cache.drafts[index].columnId = column
        cache.drafts[index].state = .queued
        guard persist() else { return }
        await flushQueue()
    }
    func sync() async { await refresh(); await flushQueue() }
    func flushQueue() async {
        guard connected, !sending, !refreshing, let client else { return }
        sending = true
        for id in cache.drafts.filter({ $0.state == .queued }).map(\.id) {
            guard let index = cache.drafts.firstIndex(where: { $0.id == id }) else { continue }
            let draft = cache.drafts[index]
            guard let project = draft.projectKey, let column = draft.columnId, self.project(for: project)?.columns.contains(where: { $0.id == column }) == true else {
                cache.drafts[index].state = .draft
                cache.drafts[index].error = "Choose a current project and list."
                persist(); continue
            }
            // If a POST times out, it is not safe to assume it failed. Quarantine rather than blindly retry.
            cache.drafts[index].state = .sending
            guard persist() else { cache.drafts[index].state = .queued; break }
            do {
                let receipt: IssueReceipt = try await client.call("create_issue", ["projectKey": project, "columnId": column, "title": draft.title, "description": draft.text + "\n\nCapture reference: " + draft.marker])
                guard let current = cache.drafts.firstIndex(where: { $0.id == id }) else { break }
                cache.drafts[current].state = .synced; cache.drafts[current].receipt = receipt.identifier
                cache.drafts[current].error = nil
                log("Added to Plan", receipt.identifier + " · " + draft.title)
            } catch {
                guard let current = cache.drafts.firstIndex(where: { $0.id == id }) else { break }
                cache.drafts[current].state = .uncertain
                cache.drafts[current].error = "Delivery may not have completed. Verify before retrying. " + error.localizedDescription
                message = cache.drafts[current].error
                persist()
                break
            }
        }
        sending = false
        await refresh()
    }
    func reconcile(_ id: UUID) async {
        guard let index = cache.drafts.firstIndex(where: { $0.id == id }), cache.drafts[index].state == .uncertain,
              let route = cache.drafts[index].projectKey, let client else { return }
        let draft = cache.drafts[index]
        do {
            let candidates: [PlanIssue] = try await client.call("search_issues", ["projectKey": route, "q": draft.marker, "limit": 30])
            for issue in candidates {
                let detail: IssueDetail = try await client.call("get_issue", ["issueId": issue.id])
                if detail.description.contains(draft.marker) {
                    guard let current = cache.drafts.firstIndex(where: { $0.id == id && $0.state == .uncertain }) else { return }
                    cache.drafts[current].state = .synced; cache.drafts[current].receipt = detail.identifier; cache.drafts[current].error = nil
                    persist(); await refresh(); return
                }
            }
            guard let current = cache.drafts.firstIndex(where: { $0.id == id && $0.state == .uncertain }) else { return }
            cache.drafts[current].error = "No matching capture reference found. Confirm the item is absent in Plan before resetting this draft."
            persist()
        } catch { message = error.localizedDescription }
    }
    func resetUncertain(_ id: UUID) {
        if let index = cache.drafts.firstIndex(where: { $0.id == id }), cache.drafts[index].state == .uncertain {
            cache.drafts[index].state = .draft; cache.drafts[index].error = nil; persist()
        }
    }
    func read<T: Decodable>(_ tool: String, _ arguments: [String: Any]) async throws -> T {
        guard let client else { throw PlanError.message("Connect to Plan in Settings.") }
        return try await client.call(tool, arguments)
    }
    @discardableResult func mutate(_ tool: String, _ arguments: [String: Any], title: String) async -> Bool {
        guard let client, connected else { message = "Reconnect to Plan first. Captures can be saved offline."; return false }
        do {
            try await client.perform(tool, arguments)
            log(title, "Saved to Plan")
            await refresh()
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }
    func move(_ issue: PlanIssue, to column: PlanColumn) async {
        guard project(for: issue)?.columns.contains(where: { $0.id == column.id }) == true else { return }
        _ = await mutate("update_issue", ["issueId": issue.id, "columnId": column.id], title: "Moved \(issue.identifier) to \(column.name)")
    }
    func addDocument(project: String, issueId: Int, title: String, content: String) async -> Bool {
        guard let client, connected else { message = "Connect to Plan first."; return false }
        do {
            let receipt: IDReceipt = try await client.call("create_document", ["projectKey": project, "title": title, "content": content])
            do { try await client.perform("link_document_issue", ["documentId": receipt.id, "issueId": issueId]) }
            catch { message = "Document \(receipt.id) was created but could not be linked. Link it in Plan rather than creating another copy."; return false }
            log("Attached document", title); return true
        } catch { message = error.localizedDescription; return false }
    }

    func prompt(mode: HandoffMode, text: String, target: PlanIssue? = nil, reference: String? = nil) -> String {
        let scope = target.map { "Existing work item: \($0.identifier) — \($0.title). Read it before making any changes." }
            ?? reference.map { "Existing capture: \($0). Read it before making changes." }
            ?? "Ask me if the target project or action is unclear. Use the existing Plan workspace."
        return """
        Executive Queer — \(mode.rawValue)
        Use my existing It's a Plan MCP integration. \(scope)
        \(mode.instruction)
        Do not invent IDs or statuses. Ask before destructive or consequential actions. Keep a traceable record of actual results in Plan.
        My request:
        \(text)
        """
    }
    func recordHandoff(_ mode: HandoffMode, target: String) { log("ChatGPT handoff · \(mode.rawValue)", target + " — submitted by you in ChatGPT; refresh Plan for results.") }
}
