import SwiftUI

struct AIWorkspaceView: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var mode: HandoffMode = .organize
    @State private var text = ""
    @State private var taskID: Int?
    @State private var showPrompt = false
    private var target: PlanIssue? { store.allIssues.first { $0.id == taskID } }
    private var prompt: String { store.prompt(mode: mode, text: text, target: target) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack { Image(systemName: "sparkles").foregroundStyle(EQTheme.rose).font(.title); Text("AI workspace").font(.largeTitle.weight(.light)) }
                Surface {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Work mode", selection: $mode) {
                            ForEach(HandoffMode.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        Text(mode.instruction).font(.subheadline).foregroundStyle(.secondary)
                        Picker("Related task", selection: $taskID) {
                            Text("New request").tag(nil as Int?)
                            ForEach(store.allIssues) { Text("\($0.identifier) · \($0.title)").tag(Optional($0.id)) }
                        }
                        TextEditor(text: $text).frame(minHeight: 140).scrollContentBackground(.hidden).accessibilityLabel("What do you want ChatGPT to do?")
                            .background(EQTheme.canvas, in: RoundedRectangle(cornerRadius: 10))
                        Button { showPrompt = true } label: { Label("Review handoff", systemImage: "sparkles") }
                            .buttonStyle(.borderedProminent).tint(EQTheme.orange)
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                Surface {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Existing ChatGPT subscription", systemImage: "link").font(.headline)
                        Text("Executive Queer prepares a prompt for your Plan integration. You submit it in ChatGPT, which can organize and perform supported work. No paid OpenAI API key is needed here. This app does not run ChatGPT in the background or automatically read private chat history.").foregroundStyle(.secondary).font(.subheadline)
                        Button("Open ChatGPT") { openURL(URL(string: "https://chatgpt.com/")!) }
                    }
                }
            }.padding()
        }
        .sheet(isPresented: $showPrompt) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Review what will be copied").font(.headline)
                    ScrollView { Text(prompt).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    HStack {
                        ShareLink(item: prompt)
                        Spacer()
                        Button("Copy only") { Clipboard.copy(prompt) }
                        Button("Copy & open ChatGPT") {
                            Clipboard.copy(prompt)
                            store.recordHandoff(mode, target: target?.identifier ?? "New request")
                            showPrompt = false
                            openURL(URL(string: "https://chatgpt.com/")!)
                        }.buttonStyle(.borderedProminent)
                    }
                }.padding().navigationTitle("ChatGPT handoff")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showPrompt = false } } }
            }.frame(minWidth: 320, minHeight: 420)
        }
    }
}

struct ActivityView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var remote: [PlanActivity] = []
    @State private var errorText: String?
    @State private var project = ""
    var body: some View {
        List {
            Section("Plan activity") {
                Picker("Project", selection: $project) {
                    Text("Select project").tag("")
                    ForEach(store.projects, id: \.project.id) { Text($0.project.name).tag($0.project.route) }
                }
                if let errorText { Text(errorText).foregroundStyle(.secondary) }
                ForEach(remote) { EventRow(event: $0) }
                if remote.isEmpty && errorText == nil { Text("No recent activity").foregroundStyle(.secondary) }
            }
            Section("On this device") {
                ForEach(store.cache.events) { event in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(event.title).fontWeight(.medium)
                        Text(event.detail).font(.subheadline).foregroundStyle(.secondary)
                        Text(event.date.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Activity")
        .onAppear { if project.isEmpty { project = store.selectedProject ?? "" } }
        .task(id: project) { await load() }
        .refreshable { await store.sync(); await load() }
    }
    private func load() async {
        guard !project.isEmpty else { remote = []; return }
        do {
            let page: ActivityPage = try await store.read("get_project_activity", ["projectKey": project, "limit": 50])
            remote = page.items; errorText = nil
        } catch { errorText = error.localizedDescription; remote = [] }
    }
}

struct SettingsView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var endpoint = ""
    @State private var key = ""
    @State private var saving = false
    @State private var confirm = false
    @State private var notify = TaskNotifications.enabled
    var body: some View {
        Form {
            Section("It's a Plan") {
                TextField("HTTPS MCP endpoint", text: $endpoint)
                    #if os(iOS)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    #endif
                SecureField("Plan API key", text: $key)
                Text("Use a scoped API key from your own It's a Plan instance. Credentials are stored in the system Keychain, never in the repository.").font(.caption).foregroundStyle(.secondary)
                Button(store.configured ? "Update connection" : "Connect to Plan") {
                    saving = true
                    Task {
                        await store.configure(endpoint: endpoint, key: key)
                        if store.configured && store.cache.server == endpoint.trimmingCharacters(in: .whitespacesAndNewlines) { key = "" }
                        saving = false
                    }
                }.buttonStyle(.borderedProminent).disabled(saving || key.isEmpty || endpoint.isEmpty)
                if store.configured {
                    Button("Synchronize now") { Task { await store.sync() } }
                    Button("Disconnect", role: .destructive) { confirm = true }.disabled(store.refreshing || store.sending)
                }
                if let lastSync = store.cache.lastSync { LabeledContent("Last synced", value: lastSync.formatted()) }
                Text(store.connected ? "Connected" : "Offline or not connected").foregroundStyle(store.connected ? .green : .secondary)
            }
            Section("AI integration") {
                LabeledContent("Provider", value: "Existing ChatGPT")
                LabeledContent("AI API key", value: "Not required")
                Text("Copy a task handoff to ChatGPT, use your existing MCP integration, then synchronize results from Plan.").font(.caption)
            }
            Section("Notifications") {
                Toggle("Notify when sync finds completed tasks", isOn: $notify)
                    .onChange(of: notify) { _, enabled in
                        Task {
                            do { let allowed = try await TaskNotifications.configure(enabled); if allowed != enabled { notify = allowed } }
                            catch { store.message = error.localizedDescription; notify = false }
                        }
                    }
                Text("Notifications reflect changes detected during app synchronization. This is not a remote push service or an independent AI worker.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Privacy") {
                Text("Local captures and cached task data are stored in this app's container. Task data goes only to your configured Plan server. ChatGPT receives context only when you paste or share it. Use HTTPS over your local network or tailnet.").font(.caption)
            }
            Section("About") { BrandMark(); Text("Executive function. Queer edition."); Text("1.0.0 · SweenLab").font(.caption).foregroundStyle(.secondary) }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .onAppear { endpoint = store.cache.server }
        .confirmationDialog("Disconnect and clear cached Plan data?", isPresented: $confirm) {
            Button("Disconnect", role: .destructive) { store.disconnect(); key = "" }
        } message: { Text("Your local captures remain. Existing Plan tasks are not deleted.") }
    }
}
