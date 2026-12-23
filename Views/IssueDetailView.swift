import SwiftUI

struct IssueDetailView: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.openURL) private var openURL
    let issue: PlanIssue
    var openSubtask: ((PlanIssue) -> Void)?
    @State private var detail: IssueDetail?
    @State private var documents: [PlanDocumentLink] = []
    @State private var activity: [PlanActivity] = []
    @State private var busy = false
    @State private var loadError: String?
    @State private var panel: DetailPanel?
    @State private var comment = ""
    @State private var newChecklist = ""
    @State private var checklistTitle = ""
    @State private var selectedChecklist: Int?
    @State private var confirmComplete = false
    @State private var subtask: PlanIssue?
    @State private var selectedDoc: PlanDocumentLink?
    @State private var mode: HandoffMode = .collaborate
    private var setup: PlanProjectSetup? { store.project(for: issue) ?? store.project(for: issue.projectKey) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(issue.identifier).font(.caption.monospaced()).foregroundStyle(EQTheme.rose)
                    Spacer()
                    Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain)
                }
                Text(detail?.title ?? issue.title).font(.title.weight(.light))
                if let detail {
                    HStack {
                        if let setup {
                            Menu {
                                ForEach(setup.orderedColumns) { column in
                                    Button(column.name) { Task { await changeStatus(column) } }
                                }
                            } label: {
                                Label(setup.columns.first { $0.id == detail.columnId }?.name ?? "Status", systemImage: "circle.inset.filled")
                                    .foregroundStyle(EQTheme.rose)
                            }
                        }
                        Spacer()
                        Button { panel = .edit } label: { Label("Edit", systemImage: "pencil") }.buttonStyle(.bordered)
                    }
                    if let setup, let done = setup.columns.first(where: { $0.isComplete }), detail.columnId != done.id {
                        Button { confirmComplete = true } label: { Label("Mark complete", systemImage: "checkmark.circle") }
                            .buttonStyle(.borderedProminent).tint(EQTheme.orange).disabled(!store.connected)
                    } else if let setup, setup.columns.first(where: { $0.id == detail.columnId })?.isComplete == true, let reopen = setup.defaultColumn {
                        Button("Reopen") { Task { await changeStatus(reopen) } }.buttonStyle(.bordered)
                    }
                    if let loadError { Text(loadError).font(.caption).foregroundStyle(.secondary) }
                    if let priority = detail.priority { Text("Priority: " + priority.capitalized).font(.caption).foregroundStyle(.secondary) }
                    if let due = detail.dueDate { Text("Due: " + due).font(.caption).foregroundStyle(.secondary) }
                    Surface {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("Description").font(.headline)
                            if detail.description.isEmpty { Text("No description").foregroundStyle(.secondary) }
                            else { Text(detail.description).textSelection(.enabled) }
                        }
                    }
                    handoff
                    checklists(detail)
                    subtasks(detail)
                    documentSection
                    activitySection
                } else if busy {
                    ProgressView("Loading task...")
                } else {
                    ContentUnavailableView("Task details unavailable", systemImage: "wifi.exclamationmark", description: Text(loadError ?? "Connect to Plan and refresh."))
                }
            }.padding()
        }
        .navigationTitle(issue.identifier)
        .task(id: issue.id) { await load() }
        .refreshable { await load() }
        .sheet(item: $panel, onDismiss: { Task { await load() } }) { p in
            switch p {
            case .edit:
                if let detail { EditIssueView(detail: detail) { await load() }.frame(minWidth: 320, minHeight: 390) }
            case .checklist:
                actionSheet("New checklist", label: "Name", text: $newChecklist) {
                    if await store.mutate("create_checklist", ["issueId": issue.id, "title": newChecklist], title: "Created checklist") { newChecklist = ""; panel = nil; await load() }
                }
            case .item:
                actionSheet("New checklist item", label: "Item", text: $checklistTitle) {
                    guard let selectedChecklist else { return }
                    if await store.mutate("create_checklist_item", ["checklistId": selectedChecklist, "content": checklistTitle], title: "Added checklist item") { checklistTitle = ""; panel = nil; await load() }
                }
            case .subtask:
                if let setup { NewTaskView(setup: setup, parent: issue).frame(minWidth: 320, minHeight: 390) }
            case .document:
                if let setup { NewDocumentView(route: setup.project.route, issueId: issue.id) { await load() }.frame(minWidth: 320, minHeight: 420) }
            }
        }
        .sheet(item: $subtask) { child in IssueDetailView(issue: child).frame(minWidth: 320, minHeight: 440) }
        .sheet(item: $selectedDoc) { link in DocumentView(link: link).frame(minWidth: 320, minHeight: 440) }
        .confirmationDialog("Mark \(issue.identifier) complete?", isPresented: $confirmComplete) {
            Button("Mark complete") {
                if let column = setup?.columns.first(where: { $0.isComplete }) { Task { await changeStatus(column) } }
            }
        } message: { Text("This changes the work item in Plan. Check that the work is actually complete.") }
    }
    private var handoff: some View {
        Surface {
            VStack(alignment: .leading, spacing: 10) {
                Label("Work with ChatGPT", systemImage: "sparkles").font(.headline).foregroundStyle(EQTheme.rose)
                Picker("Mode", selection: $mode) { ForEach(HandoffMode.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                Button {
                    Clipboard.copy(store.prompt(mode: mode, text: "Work with me on this task.", target: issue))
                    store.recordHandoff(mode, target: issue.identifier)
                    openURL(URL(string: "https://chatgpt.com/")!)
                } label: { Label("Copy prompt & open ChatGPT", systemImage: "arrow.up.right") }
                .buttonStyle(.borderedProminent)
                Text("Paste the prompt in your existing ChatGPT conversation. Results saved through Plan will appear after refresh.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private func checklists(_ current: IssueDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Checklists").font(.title3.weight(.light)); Spacer(); Button { panel = .checklist } label: { Image(systemName: "plus.circle") } }
            ForEach(current.checklists) { checklist in
                Surface {
                    VStack(alignment: .leading, spacing: 10) {
                        let complete = checklist.items.filter(\.done).count
                        HStack { Text(checklist.title).font(.headline); Spacer(); Text("\(complete)/\(checklist.items.count)").font(.caption).foregroundStyle(.secondary) }
                        if !checklist.items.isEmpty { ProgressView(value: Double(complete), total: Double(checklist.items.count)).tint(EQTheme.rose) }
                        ForEach(checklist.items) { item in
                            Button {
                                Task {
                                    if await store.mutate("update_checklist_item", ["itemId": item.id, "done": !item.done], title: "Updated checklist") { await load() }
                                }
                            } label: {
                                HStack(alignment: .top) {
                                    Image(systemName: item.done ? "checkmark.circle.fill" : "circle").foregroundStyle(item.done ? EQTheme.orange : .secondary)
                                    Text(item.content).strikethrough(item.done).foregroundStyle(item.done ? .secondary : .primary)
                                    Spacer(minLength: 0)
                                }
                            }.buttonStyle(.plain).accessibilityLabel(item.content).accessibilityValue(item.done ? "Completed" : "Not completed").disabled(!store.connected)
                        }
                        Button { selectedChecklist = checklist.id; panel = .item } label: { Label("Add item", systemImage: "plus") }.font(.caption)
                    }
                }
            }
        }
    }
    private func subtasks(_ current: IssueDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Subtasks").font(.title3.weight(.light)); Spacer(); Button { panel = .subtask } label: { Image(systemName: "plus.circle") } }
            ForEach(current.subtasks) { child in
                Button {
                    if let openSubtask { openSubtask(child) } else { subtask = child }
                } label: { Surface { IssueRow(issue: child, column: setup?.columns.first { $0.id == child.columnId }) } }.buttonStyle(.plain)
            }
        }
    }
    private var documentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Documents").font(.title3.weight(.light)); Spacer(); Button { panel = .document } label: { Image(systemName: "plus.circle") } }
            ForEach(documents) { doc in
                Button { selectedDoc = doc } label: { Label(doc.title, systemImage: "doc.text") }.buttonStyle(.plain)
            }
        }
    }
    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Activity").font(.title3.weight(.light))
            ForEach(activity) { event in EventRow(event: event) }
            TextEditor(text: $comment).frame(minHeight: 72).accessibilityLabel("Write a comment")
                .scrollContentBackground(.hidden).padding(4).background(EQTheme.surface, in: RoundedRectangle(cornerRadius: 10))
            Button("Post comment") {
                Task {
                    if await store.mutate("add_comment", ["issueId": issue.id, "body": comment], title: "Posted comment") { comment = ""; await load() }
                }
            }.buttonStyle(.bordered).disabled(comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !store.connected)
        }
    }
    private func actionSheet(_ title: String, label: String, text: Binding<String>, action: @escaping () async -> Void) -> some View {
        NavigationStack {
            Form { TextField(label, text: text) }
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { panel = nil } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add") { Task { await action() } }.disabled(text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }.frame(minWidth: 300, minHeight: 180)
    }
    private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            detail = try await store.read("get_issue", ["issueId": issue.id])
            loadError = nil
            if let setup {
                do { documents = try await store.read("list_issue_documents", ["issueId": issue.id, "projectKey": setup.project.route]) }
                catch { documents = []; loadError = "Documents unavailable: " + error.localizedDescription }
            }
            do {
                let page: ActivityPage = try await store.read("list_issue_activity", ["issueId": issue.id, "limit": 50])
                activity = page.items
            } catch { activity = []; loadError = "Activity unavailable: " + error.localizedDescription }
        } catch { loadError = error.localizedDescription }
    }
    private func changeStatus(_ column: PlanColumn) async {
        if await store.mutate("update_issue", ["issueId": issue.id, "columnId": column.id], title: "Moved \(issue.identifier) to \(column.name)") { await load() }
    }
    enum DetailPanel: String, Identifiable { case edit, checklist, item, subtask, document; var id: String { rawValue } }
}

struct EditIssueView: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let detail: IssueDetail
    let onSave: () async -> Void
    @State private var title = ""
    @State private var description = ""
    @State private var priority = ""
    @State private var saving = false
    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextEditor(text: $description).frame(minHeight: 140).accessibilityLabel("Description")
                Picker("Priority", selection: $priority) {
                    Text("Unchanged").tag("")
                    ForEach(["urgent", "high", "medium", "low"], id: \.self) { Text($0.capitalized).tag($0) }
                }
            }.navigationTitle("Edit task").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task {
                            do {
                                let current: IssueDetail = try await store.read("get_issue", ["issueId": detail.id])
                                guard current.updatedAt == detail.updatedAt else { store.message = "This task changed elsewhere. Close and reload before editing."; saving = false; return }
                                var args: [String: Any] = ["issueId": detail.id, "title": title, "description": description]
                                if !priority.isEmpty { args["priority"] = priority }
                                if await store.mutate("update_issue", args, title: "Edited \(detail.identifier)") { await onSave(); dismiss() }
                            } catch { store.message = error.localizedDescription }
                            saving = false
                        }
                    }.disabled(saving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.onAppear { title = detail.title; description = detail.description; priority = detail.priority ?? "" }
        }
    }
}

struct NewDocumentView: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let route: String
    let issueId: Int
    let onSave: () async -> Void
    @State private var title = ""
    @State private var content = ""
    @State private var saving = false
    var body: some View {
        NavigationStack {
            Form { TextField("Document title", text: $title); TextEditor(text: $content).frame(minHeight: 180).accessibilityLabel("Document content") }
                .navigationTitle("New document")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Attach") {
                            saving = true
                            Task {
                                if await store.addDocument(project: route, issueId: issueId, title: title, content: content) { await onSave(); dismiss() }
                                saving = false
                            }
                        }.disabled(saving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }
    }
}

struct DocumentView: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let link: PlanDocumentLink
    @State private var doc: PlanDocument?
    @State private var errorText: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                if let doc { Text(doc.content).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                else if let errorText { Text(errorText).foregroundStyle(.secondary).padding() }
                else { ProgressView() }
            }.navigationTitle(link.title).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } } }
            .task { do { doc = try await store.read("get_document", ["documentId": link.documentId]) } catch { errorText = error.localizedDescription } }
        }
    }
}
struct EventRow: View {
    let event: PlanActivity
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(event.actorName ?? "Plan").font(.subheadline.weight(.medium))
                Text(event.action ?? event.kind).font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            if let issueTitle = event.issueTitle { Text(issueTitle).font(.caption).foregroundStyle(EQTheme.rose) }
            if let body = event.body, !body.isEmpty { Text(body).textSelection(.enabled).font(.subheadline) }
            Text(event.createdAt.prefix(19).replacingOccurrences(of: "T", with: " ")).font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
