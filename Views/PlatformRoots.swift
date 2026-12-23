import SwiftUI

struct PhoneRoot: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var section: WorkspaceSection = .home
    @State private var homePath: [PlanIssue] = []
    @State private var projectPath: [PlanIssue] = []
    @State private var showSettings = false

    var body: some View {
        TabView(selection: $section) {
            NavigationStack(path: $homePath) {
                HomeView(openIssue: { homePath.append($0) }, openInbox: { section = .inbox }, openProjects: { section = .projects })
                    .navigationDestination(for: PlanIssue.self) { IssueDetailView(issue: $0) }
                    .toolbar { ToolbarItem(placement: .primaryAction) { Button { showSettings = true } label: { Image(systemName: "gearshape") } } }
            }.tabItem { Label("Home", systemImage: "house") }.tag(WorkspaceSection.home)
            NavigationStack { InboxView().navigationTitle("Inbox") }
                .tabItem { Label("Inbox", systemImage: "tray") }.badge(store.inbox.count).tag(WorkspaceSection.inbox)
            NavigationStack(path: $projectPath) {
                ProjectsView(board: false) { projectPath.append($0) }
                    .navigationTitle("Projects")
                    .navigationDestination(for: PlanIssue.self) { IssueDetailView(issue: $0) }
            }.tabItem { Label("Projects", systemImage: "rectangle.split.3x1") }.tag(WorkspaceSection.projects)
            NavigationStack { AIWorkspaceView() }.tabItem { Label("AI", systemImage: "sparkles") }.tag(WorkspaceSection.ai)
            NavigationStack { ActivityView() }.tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }.tag(WorkspaceSection.activity)
        }
        .sheet(isPresented: $showSettings) { NavigationStack { SettingsView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSettings = false } } } } }
        .onChange(of: store.pendingCapture) { _, pending in if pending { section = .home; homePath = [] } }
    }
}

#if os(iOS)
struct TabletRoot: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @State private var section: WorkspaceSection? = .projects
    @State private var selectedIssue: PlanIssue?
    @State private var compactIssue: PlanIssue?
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var capture = false

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $section) {
                Section("Workspace") {
                    ForEach(WorkspaceSection.allCases) { choice in Label(choice.rawValue, systemImage: choice.icon).tag(choice) }
                }
                Section("Projects") {
                    ForEach(store.projects, id: \.project.id) { setup in
                        Button {
                            store.selectedProject = setup.project.route; section = .projects; selectedIssue = nil
                        } label: { Label(setup.project.name, systemImage: "folder") }
                    }
                }
            }.listStyle(.sidebar).navigationTitle("Executive Queer")
                .toolbar { ToolbarItem(placement: .primaryAction) { Button { capture = true } label: { Image(systemName: "plus.square") } } }
        } detail: {
            HStack(alignment: .top, spacing: 0) {
                main.frame(maxWidth: .infinity, maxHeight: .infinity)
                if horizontalSize == .regular, let selectedIssue, section == .projects {
                    Divider()
                    VStack(spacing: 0) {
                        HStack { Spacer(); Button("Close", systemImage: "xmark") { self.selectedIssue = nil }.labelStyle(.iconOnly).padding(10) }
                        IssueDetailView(issue: selectedIssue, openSubtask: { self.selectedIssue = $0 }).id(selectedIssue.id)
                    }.frame(minWidth: 280, idealWidth: 320, maxWidth: 370)
                }
            }
            .navigationTitle(section?.rawValue ?? "Workspace")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { Task { await store.sync() } } label: { Image(systemName: "arrow.clockwise") }
                    Button { capture = true } label: { Label("Capture", systemImage: "plus") }
                }
            }
        }
        .sheet(isPresented: $capture) { NavigationStack { CaptureWindow().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { capture = false } } } } }
        .sheet(item: $compactIssue) { issue in NavigationStack { IssueDetailView(issue: issue).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Close") { compactIssue = nil } } } } }
        .onChange(of: store.pendingCapture) { _, value in if value { capture = true } }
    }
    private func select(_ issue: PlanIssue) {
        if horizontalSize == .regular && section == .projects { selectedIssue = issue } else { compactIssue = issue }
    }
    @ViewBuilder private var main: some View {
        switch section ?? .home {
        case .home: HomeView(openIssue: select, openInbox: { section = .inbox }, openProjects: { section = .projects })
        case .inbox: InboxView()
        case .projects: ProjectsView(board: horizontalSize == .regular, selectedIssue: selectedIssue?.id, openIssue: select)
        case .ai: AIWorkspaceView()
        case .activity: ActivityView()
        case .settings: SettingsView()
        }
    }
}
#endif

#if os(macOS)
struct MacRoot: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @State private var section: WorkspaceSection? = .projects
    @State private var selectedIssue: PlanIssue?
    @State private var inspector = true
    @State private var columns = NavigationSplitViewVisibility.all

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $section) {
                Section("Workspace") {
                    ForEach(WorkspaceSection.allCases.filter { $0 != .settings }) { item in
                        Label(item.rawValue, systemImage: item.icon).tag(item)
                    }
                }
                Section("Projects") {
                    ForEach(store.projects, id: \.project.id) { setup in
                        Button {
                            store.selectedProject = setup.project.route; section = .projects; selectedIssue = nil; inspector = true
                        } label: { Label(setup.project.name, systemImage: "folder") }.buttonStyle(.plain)
                    }
                }
            }
            .listStyle(.sidebar).navigationTitle("Executive Queer")
            .navigationSplitViewColumnWidth(min: 180, ideal: 215, max: 275)
            .safeAreaInset(edge: .bottom) {
                SettingsLink { Label("Settings", systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading) }
                    .buttonStyle(.plain).padding()
            }
        } detail: {
            main
                .inspector(isPresented: $inspector) {
                    if let selectedIssue {
                        IssueDetailView(issue: selectedIssue, openSubtask: { self.selectedIssue = $0 }).id(selectedIssue.id)
                            .inspectorColumnWidth(min: 285, ideal: 350, max: 500)
                    } else {
                        ContentUnavailableView("Select a task", systemImage: "sidebar.right", description: Text("View details, checklists and activity."))
                            .inspectorColumnWidth(min: 285, ideal: 320, max: 500)
                    }
                }
                .navigationTitle(section?.rawValue ?? "Workspace")
                .toolbar {
                    ToolbarItemGroup {
                        Button { openWindow(id: "capture") } label: { Label("Capture", systemImage: "plus") }.keyboardShortcut("n", modifiers: [.command, .shift])
                        Button { Task { await store.sync() } } label: { Label("Sync", systemImage: "arrow.clockwise") }.keyboardShortcut("r", modifiers: .command)
                        Button { inspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }
                    }
                }
        }.frame(minWidth: 760, minHeight: 480)
        .onChange(of: store.pendingCapture) { _, value in if value { openWindow(id: "capture"); store.pendingCapture = false } }
    }
    private func select(_ issue: PlanIssue) { selectedIssue = issue; inspector = true }
    @ViewBuilder private var main: some View {
        switch section ?? .home {
        case .home: HomeView(openIssue: select, openInbox: { section = .inbox }, openProjects: { section = .projects })
        case .inbox: InboxView()
        case .projects: ProjectsView(board: false, selectedIssue: selectedIssue?.id, openIssue: select)
        case .ai: AIWorkspaceView()
        case .activity: ActivityView()
        case .settings: SettingsView()
        }
    }
}
#endif
