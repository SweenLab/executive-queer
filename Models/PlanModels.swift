import Foundation

struct PlanProject: Codable, Identifiable, Hashable {
    let id: Int
    let key: String
    let name: String
    let ref: String?
    let archivedAt: String?
    let mcpEnabled: Bool?
    var route: String { ref ?? key }
}

struct PlanColumn: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let stateType: String
    let color: String?
    let position: Int
    var isComplete: Bool { stateType == "completed" }
}
struct PlanProjectSetup: Codable {
    let project: PlanProject
    let columns: [PlanColumn]
    var orderedColumns: [PlanColumn] { columns.sorted { $0.position < $1.position } }
    var defaultColumn: PlanColumn? { orderedColumns.first { $0.stateType == "unstarted" } ?? orderedColumns.first { $0.stateType == "backlog" } }
}

struct PlanIssue: Codable, Identifiable, Hashable {
    let id: Int
    let identifier: String
    let title: String
    let columnId: Int
    let parentId: Int?
    let priority: String?
    let updatedAt: String?
    let position: Double?
    var projectKey: String { String(identifier.split(separator: "-").dropLast().joined(separator: "-")) }
}

struct IssueDetail: Codable {
    let id: Int
    let identifier: String
    let title: String
    let description: String
    let columnId: Int
    let priority: String?
    let dueDate: String?
    let updatedAt: String?
    let checklists: [PlanChecklist]
    let subtasks: [PlanIssue]
}
struct PlanChecklist: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let items: [ChecklistItem]
    let position: Int?
}
struct ChecklistItem: Codable, Identifiable, Hashable {
    let id: Int
    let content: String
    let done: Bool
    let position: Int?
}
struct PlanDocumentLink: Codable, Identifiable {
    let documentId: Int
    let title: String
    var id: Int { documentId }
}
struct PlanDocument: Codable {
    let id: Int
    let title: String
    let content: String
    let version: Int?
}
struct PlanActivity: Codable, Identifiable {
    let id: Int
    let kind: String
    let action: String?
    let actorName: String?
    let body: String?
    let createdAt: String
    let issueId: Int?
    let issueTitle: String?
}
struct ActivityPage: Codable {
    let items: [PlanActivity]
}
struct IssueReceipt: Codable {
    let id: Int
    let identifier: String
}
struct IDReceipt: Codable { let id: Int }
struct CaptureDraft: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var created = Date()
    var projectKey: String?
    var columnId: Int?
    var state: CaptureState = .draft
    var error: String?
    var receipt: String?
    var title: String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        return String(line.prefix(100))
    }
    var marker: String { "EQ-CAPTURE-\(id.uuidString)" }
}
enum CaptureState: String, Codable { case draft, queued, sending, uncertain, synced }
struct LocalEvent: Codable, Identifiable {
    var id = UUID()
    var title: String
    var detail: String
    var date = Date()
}
struct WorkspaceCache: Codable {
    var server: String = ""
    var setups: [PlanProjectSetup] = []
    var issues: [String: [PlanIssue]] = [:]
    var drafts: [CaptureDraft] = []
    var events: [LocalEvent] = []
    var lastSync: Date?
}
enum WorkspaceSection: String, CaseIterable, Identifiable {
    case home = "Home", inbox = "Inbox", projects = "Projects", ai = "AI workspace", activity = "Activity", settings = "Settings"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: "house"
        case .inbox: "tray"
        case .projects: "rectangle.split.3x1"
        case .ai: "sparkles"
        case .activity: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }
}
enum HandoffMode: String, CaseIterable, Identifiable {
    case organize = "Organize", collaborate = "Collaborate", execute = "Execute"
    var id: String { rawValue }
    var instruction: String {
        switch self {
        case .organize: "Find the matching Plan project and tasks; split distinct ideas, propose or apply the requested non-destructive organization, avoid duplicates, and explain the resulting changes."
        case .collaborate: "Help me brainstorm, research and plan. Save useful findings to the relevant Plan issue, and create checklists or subtasks when we agree."
        case .execute: "Carry out the requested work using the capabilities available in this ChatGPT conversation. Verify results, attach findings or documents to the relevant Plan issue, report blockers, and request approval for consequential changes. Do not mark anything complete until the work is verified."
        }
    }
}
