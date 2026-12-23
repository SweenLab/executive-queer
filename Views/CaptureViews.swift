import SwiftUI
import UniformTypeIdentifiers

struct Composer: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var text = ""
    @State private var voice = VoiceCapture()
    @State private var startingVoice = false
    @State private var fileImport = false
    @FocusState private var focused: Bool
    var compact = false
    var body: some View {
        Surface {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    if text.isEmpty { Text("What's on your mind?").foregroundStyle(.secondary).padding(.top, 9).padding(.leading, 5).allowsHitTesting(false) }
                    TextEditor(text: $text).scrollContentBackground(.hidden).background(.clear)
                        .frame(minHeight: compact ? 76 : 110).focused($focused)
                        .accessibilityLabel("Capture your idea")
                        .background(.clear)
                }
                if voice.recording { Label("Listening on device", systemImage: "waveform").foregroundStyle(EQTheme.rose) }
                if let error = voice.error { Text(error).font(.caption).foregroundStyle(.secondary) }
                HStack {
                    Button {
                        if voice.recording { voice.stop(); startingVoice = false }
                        else {
                            startingVoice = true
                            Task { await voice.start(); startingVoice = false }
                        }
                    } label: {
                        Image(systemName: voice.recording ? "stop.circle.fill" : "mic")
                            .font(.title2).foregroundStyle(EQTheme.rose)
                    }.buttonStyle(.plain).disabled(startingVoice)
                    .accessibilityLabel(voice.recording ? "Stop dictation" : "Dictate idea")
                    Button { fileImport = true } label: { Image(systemName: "paperclip").font(.title3) }
                        .buttonStyle(.plain).accessibilityLabel("Import a text document")
                    Spacer()
                    Button {
                        if let _ = store.saveDraft(text) { text = ""; focused = false }
                    } label: { Label("Capture", systemImage: "arrow.down.to.line").fontWeight(.medium) }
                    .buttonStyle(.borderedProminent).tint(EQTheme.orange)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            }
        }
        .onChange(of: voice.transcript) { old, new in
            if !old.isEmpty, text.hasSuffix(old) { text = String(text.dropLast(old.count)) }
            if !new.isEmpty { if !text.isEmpty && !text.hasSuffix(" ") && !text.hasSuffix("\n") { text += " " }; text += new }
        }
        .onDisappear { voice.stop() }
        .fileImporter(isPresented: $fileImport, allowedContentTypes: [.plainText, .text, .url]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let content = try String(contentsOf: url, encoding: .utf8)
                text += (text.isEmpty ? "" : "\n\n") + content
            } catch { store.message = "Couldn't read this text file. " + error.localizedDescription }
        }
        .onChange(of: store.pendingCapture) { _, value in if value { focused = true; store.pendingCapture = false } }
    }
}

struct InboxView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var selected: CaptureDraft?
    @State private var showCapture = true
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if showCapture { Composer(compact: true) }
                HStack {
                    Text("Inbox").font(.title2.weight(.light))
                    Spacer()
                    Text("\(store.inbox.count) items").foregroundStyle(.secondary).font(.caption)
                }
                if store.inbox.isEmpty {
                    ContentUnavailableView("All caught up", systemImage: "tray", description: Text("Capture ideas here, even when you're offline."))
                }
                ForEach(store.inbox) { draft in
                    Button { selected = draft } label: {
                        Surface {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(draft.title).font(.headline).lineLimit(2)
                                    Spacer()
                                    Text(draft.state.rawValue.capitalized).font(.caption).foregroundStyle(draft.state == .uncertain ? .orange : EQTheme.rose)
                                }
                                Text(draft.created.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                if let error = draft.error { Text(error).font(.caption).foregroundStyle(.secondary) }
                                if draft.text != draft.title { Text(draft.text).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
                            }
                        }
                    }.buttonStyle(.plain)
                }
            }.padding()
        }
        .sheet(item: $selected) { draft in DraftDetail(draftID: draft.id).frame(minWidth: 320, minHeight: 440) }
    }
}

struct DraftDetail: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let draftID: UUID
    @State private var text = ""
    @State private var project = ""
    @State private var column: Int?
    @State private var confirmDiscard = false
    @State private var confirmRetry = false
    private var draft: CaptureDraft? { store.cache.drafts.first { $0.id == draftID } }
    var body: some View {
        NavigationStack {
            Form {
                if let draft {
                    Section("Capture") {
                        TextEditor(text: $text).frame(minHeight: 125).disabled(draft.state != .draft)
                        if draft.state == .draft {
                            Button("Save edits") { store.editDraft(draftID, text: text) }
                        }
                        if let error = draft.error { Text(error).font(.caption).foregroundStyle(.orange) }
                    }
                    if draft.state != .synced {
                        Section("Send to Plan") {
                            Picker("Project", selection: $project) {
                                Text("Choose a project").tag("")
                                ForEach(store.projects, id: \.project.id) { Text($0.project.name).tag($0.project.route) }
                            }
                            if let setup = store.project(for: project) {
                                Picker("List", selection: $column) {
                                    Text("Choose a list").tag(nil as Int?)
                                    ForEach(setup.orderedColumns) { Text($0.name).tag(Optional($0.id)) }
                                }
                            }
                            Button(store.connected ? "Add to Plan" : "Queue for sync") {
                                guard let column else { return }
                                store.editDraft(draftID, text: text)
                                Task { await store.queue(draftID, project: project, column: column) }
                            }.disabled(project.isEmpty || column == nil || ![.draft, .queued].contains(draft.state))
                            if !store.configured { Text("Connect to Plan in Settings first. This capture stays on this device.").font(.caption) }
                        }
                    }
                    Section("ChatGPT") {
                        Button("Copy organization prompt and open ChatGPT") {
                            store.editDraft(draftID, text: text)
                            let prompt = store.prompt(mode: .organize, text: text, reference: draft.receipt)
                            Clipboard.copy(prompt); store.recordHandoff(.organize, target: draft.title)
                            openURL(URL(string: "https://chatgpt.com/")!)
                        }
                        Text("Paste the prompt into ChatGPT with your Plan integration. If ChatGPT creates this capture for you, discard or archive the local copy instead of submitting it again.").font(.caption).foregroundStyle(.secondary)
                    }
                    if draft.state == .uncertain {
                        Section("Delivery recovery") {
                            Button("Look for capture in Plan") { Task { await store.reconcile(draftID) } }
                            Button("Reset for manual retry", role: .destructive) { confirmRetry = true }
                        }
                    }
                    if let receipt = draft.receipt { Section("Saved") { Text(receipt).fontWeight(.medium) } }
                    Button("Discard local capture", role: .destructive) { confirmDiscard = true }.disabled(draft.state == .sending)
                }
            }
            .navigationTitle("Capture")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } } }
            .onAppear {
                if let draft { text = draft.text; project = draft.projectKey ?? store.selectedProject ?? ""; column = draft.columnId ?? store.project(for: project)?.defaultColumn?.id }
            }
            .onChange(of: project) { _, value in column = store.project(for: value)?.defaultColumn?.id }
            .confirmationDialog("Discard this local capture?", isPresented: $confirmDiscard) {
                Button("Discard", role: .destructive) { store.discardDraft(draftID); dismiss() }
            } message: { Text("This does not delete a task already created in Plan.") }
            .confirmationDialog("Have you checked Plan for an existing copy?", isPresented: $confirmRetry) {
                Button("Reset to draft", role: .destructive) { store.resetUncertain(draftID) }
            } message: { Text("Retrying an uncertain request could create a duplicate.") }
        }
    }
}

struct CaptureWindow: View {
    @Environment(WorkspaceStore.self) private var store
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BrandMark()
            Composer()
            Text("Saved to your inbox, even offline.").font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(minWidth: 300)
    }
}
