import SwiftUI

struct StatusBanner: View {
    @Environment(WorkspaceStore.self) private var store
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(store.connected ? Color.green : Color.orange).frame(width: 7, height: 7)
            Text(store.connected ? "Connected to Plan" : store.configured ? "Offline · cached data" : "Not connected")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            if store.refreshing || store.sending { ProgressView().controlSize(.small) }
            else { Button { Task { await store.sync() } } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain).accessibilityLabel("Synchronize") }
        }.padding(.horizontal)
    }
}
struct HomeView: View {
    @Environment(WorkspaceStore.self) private var store
    var openIssue: (PlanIssue) -> Void
    var openInbox: () -> Void
    var openProjects: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                BrandMark()
                Text("Make space for your ideas.").font(.largeTitle.weight(.light))
                Composer()
                HStack {
                    Button(action: openInbox) {
                        Label("Inbox · \(store.inbox.count)", systemImage: "tray").frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered)
                    Button(action: openProjects) {
                        Label("Projects", systemImage: "rectangle.split.3x1").frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))], spacing: 12) {
                    ForEach(statusSummary, id: \.0) { entry in
                        Button(action: openProjects) {
                            Surface {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("\(entry.2)").font(.system(size: 32, weight: .light)).foregroundStyle(entry.3)
                                    Label(entry.0, systemImage: entry.1).font(.subheadline)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }
                Text("Recently active").font(.title2.weight(.light))
                if store.allIssues.isEmpty {
                    ContentUnavailableView("No work items", systemImage: "rectangle.stack", description: Text("Connect to Plan to see your existing work."))
                }
                ForEach(store.allIssues.sorted { ($0.updatedAt ?? "") > ($1.updatedAt ?? "") }.prefix(6)) { issue in
                    Button { openIssue(issue) } label: {
                        Surface { IssueRow(issue: issue, column: store.project(for: issue)?.columns.first { $0.id == issue.columnId }) }
                    }.buttonStyle(.plain)
                }
            }.padding()
        }
        .background(EQTheme.canvas)
    }
    private var statusSummary: [(String, String, Int, Color)] {
        let fallback = [("Inbox", "tray", store.inbox.count, EQTheme.berry)]
        guard let setup = store.project(for: store.selectedProject) else { return fallback }
        let issues = store.issues(for: setup.project.route)
        let columns = setup.orderedColumns.filter { $0.stateType != "backlog" && $0.stateType != "canceled" }
        return columns.map { column in
            let icon = column.stateType == "completed" ? "checkmark.circle" : column.stateType == "started" ? "play.circle" : "lightbulb"
            return (column.name, icon, issues.filter { $0.columnId == column.id }.count, EQTheme.color(column.color))
        }

    }
}
struct IssueRow: View {
    let issue: PlanIssue
    let column: PlanColumn?
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(EQTheme.color(column?.color)).frame(width: 8, height: 8).padding(.top, 5)
            VStack(alignment: .leading, spacing: 5) {
                Text(issue.title).font(.body).lineLimit(2)
                HStack(spacing: 6) {
                    Text(issue.identifier).font(.caption.monospaced()).foregroundStyle(.secondary)
                    if let column { Text(column.name).font(.caption).foregroundStyle(.secondary) }
                    if let priority = issue.priority { Text(priority.capitalized).font(.caption2).foregroundStyle(EQTheme.rose) }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.accessibilityElement(children: .combine)
    }
}
struct ProjectsView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var search = ""
    @State private var board: Bool
    @State private var showCreate = false
    @State private var includeBacklog = false
    var selectedIssue: Int?
    let openIssue: (PlanIssue) -> Void
    init(board: Bool, selectedIssue: Int? = nil, openIssue: @escaping (PlanIssue) -> Void) {
        _board = State(initialValue: board); self.selectedIssue = selectedIssue; self.openIssue = openIssue
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Project", selection: Binding(get: { store.selectedProject ?? "" }, set: { store.selectedProject = $0 })) {
                    Text("All projects").tag("")
                    ForEach(store.projects, id: \.project.id) { Text($0.project.name).tag($0.project.route) }
                }.labelsHidden()
                Spacer()
                Button { showCreate = true } label: { Label("New task", systemImage: "plus") }.buttonStyle(.borderedProminent)
                    .disabled(setup == nil)
            }.padding(.horizontal)
            HStack {
                Picker("Layout", selection: $board) { Image(systemName: "list.bullet").tag(false); Image(systemName: "rectangle.split.3x1").tag(true) }
                    .pickerStyle(.segmented).frame(maxWidth: 110)
                TextField("Search tasks", text: $search).textFieldStyle(.roundedBorder)
                Menu {
                    Toggle("Show backlog", isOn: $includeBacklog)
                    Button("Refresh") { Task { await store.sync() } }
                } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
            }.padding(.horizontal)
            if let setup, board {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(setup.orderedColumns.filter { includeBacklog || $0.stateType != "backlog" }) { column in
                            boardLane(column, setup: setup)
                        }
                    }.padding(.horizontal).padding(.bottom)
                }
            } else {
                List {
                    if let setup {
                        ForEach(setup.orderedColumns.filter { includeBacklog || $0.stateType != "backlog" }) { column in
                            let items = filtered.filter { $0.columnId == column.id }
                            if !items.isEmpty { Section(column.name) { ForEach(items) { issue in taskButton(issue, column: column) } } }
                        }
                    } else {
                        ForEach(filtered) { issue in taskButton(issue, column: store.project(for: issue)?.columns.first { $0.id == issue.columnId }) }
                    }
                    if filtered.isEmpty { ContentUnavailableView("No matching tasks", systemImage: "magnifyingglass") }
                }.listStyle(.plain)
            }
            StatusBanner()
        }
        .padding(.vertical, 12)
        .sheet(isPresented: $showCreate) {
            if let setup { NewTaskView(setup: setup).frame(minWidth: 320, minHeight: 380) }
        }
    }
    private var setup: PlanProjectSetup? { store.project(for: store.selectedProject) }
    private var filtered: [PlanIssue] {
        store.issues(for: store.selectedProject).filter { issue in
            issue.parentId == nil && (search.isEmpty || "\(issue.title) \(issue.identifier)".localizedCaseInsensitiveContains(search))
        }
    }
    private func taskButton(_ issue: PlanIssue, column: PlanColumn?) -> some View {
        Button { openIssue(issue) } label: { IssueRow(issue: issue, column: column) }.buttonStyle(.plain)
            .listRowBackground(selectedIssue == issue.id ? EQTheme.berry.opacity(0.25) : Color.clear)
            .contextMenu {
                if let setup = store.project(for: issue) {
                    Menu("Move to") { ForEach(setup.orderedColumns) { c in Button(c.name) { Task { await store.move(issue, to: c) } } } }
                }
            }
    }
    private func boardLane(_ column: PlanColumn, setup: PlanProjectSetup) -> some View {
        let items = filtered.filter { $0.columnId == column.id }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle().fill(EQTheme.color(column.color)).frame(width: 10, height: 10)
                Text(column.name).font(.headline)
                Spacer()
                Text("\(items.count)").font(.caption).foregroundStyle(.secondary)
            }.padding(8)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(items) { issue in
                        Button { openIssue(issue) } label: {
                            Surface { IssueRow(issue: issue, column: nil) }
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selectedIssue == issue.id ? EQTheme.rose : .clear))
                        }.buttonStyle(.plain).draggable(String(issue.id))
                        .contextMenu {
                            Menu("Move to") { ForEach(setup.orderedColumns) { target in Button(target.name) { Task { await store.move(issue, to: target) } } } }
                        }
                    }
                }.padding(4)
            }
        }.padding(8).frame(width: 240).background(EQTheme.canvas.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first.flatMap(Int.init), let issue = filtered.first(where: { $0.id == id }) else { return false }
                Task { await store.move(issue, to: column) }
                return true
            }
    }
}
struct NewTaskView: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let setup: PlanProjectSetup
    var parent: PlanIssue? = nil
    @State private var title = ""
    @State private var description = ""
    @State private var column: Int?
    @State private var saving = false
    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextEditor(text: $description).frame(minHeight: 120).accessibilityLabel("Task description")
                Picker("List", selection: $column) {
                    Text("Choose").tag(nil as Int?)
                    ForEach(setup.orderedColumns) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            .navigationTitle(parent == nil ? "New task" : "New subtask")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        guard let column else { return }
                        saving = true
                        Task {
                            var args: [String: Any] = ["projectKey": setup.project.route, "title": title, "description": description, "columnId": column]
                            if let parent { args["parentId"] = parent.id }
                            if await store.mutate("create_issue", args, title: "Created \(title)") { dismiss() }
                            saving = false
                        }
                    }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || column == nil || saving)
                }
            }.onAppear { column = parent?.columnId ?? setup.defaultColumn?.id }
        }
    }
}
