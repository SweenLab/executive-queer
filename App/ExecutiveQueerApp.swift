import SwiftUI
#if os(iOS)
import UIKit
#endif

@main @MainActor
struct ExecutiveQueerApp: App {
    @State private var store = WorkspaceStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        #if os(macOS)
        WindowGroup("Executive Queer", id: "main") {
            MacRoot().workspaceEnvironment(store)
        }.defaultSize(width: 1160, height: 760)
        .commands {
            CommandGroup(after: .newItem) { CaptureCommand() }
            CommandMenu("Workspace") {
                Button("Synchronize") { Task { await store.sync() } }.keyboardShortcut("r", modifiers: .command)
            }
        }
        Window("Quick capture", id: "capture") {
            CaptureWindow().workspaceEnvironment(store)
        }.defaultSize(width: 440, height: 310)
        Settings {
            SettingsView().workspaceEnvironment(store, synchronize: false).frame(width: 490, height: 430)
        }
        MenuBarExtra("Executive Queer", systemImage: "checklist") {
            MenuBarCapture().workspaceEnvironment(store, synchronize: false).frame(width: 310)
        }.menuBarExtraStyle(.window)
        #else
        WindowGroup {
            Group {
                if UIDevice.current.userInterfaceIdiom == .pad { TabletRoot() }
                else { PhoneRoot() }
            }.workspaceEnvironment(store)
        }
        #endif
    }
}
private extension View {
    func workspaceEnvironment(_ store: WorkspaceStore, synchronize: Bool = true) -> some View {
        modifier(WorkspaceLifecycle(store: store, synchronize: synchronize))
    }
}
@MainActor
private struct WorkspaceLifecycle: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let store: WorkspaceStore
    var synchronize: Bool
    func body(content: Content) -> some View {
        content.environment(store)
            .tint(EQTheme.orange)
            .preferredColorScheme(.dark)
            .alert("Executive Queer", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
                Button("OK") { store.message = nil }
            } message: { Text(store.message ?? "") }
            .task {
                store.importCaptures()
                if synchronize { await store.sync() }
                // Active app refresh only, not a hidden AI worker or background task.
                if synchronize {
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(90)) } catch { break }
                        if phase == .active { await store.sync() }
                    }
                }
            }
            .onChange(of: phase) { _, value in
                if value == .active {
                    store.importCaptures()
                    if synchronize { Task { await store.sync() } }
                }
            }
            .onOpenURL { url in
                if url.scheme == "executivequeer" && url.host == "capture" {
                    store.pendingCapture = true
                    store.importCaptures()
                }
            }
    }
}
#if os(macOS)
private struct CaptureCommand: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Quick Capture") { openWindow(id: "capture") }.keyboardShortcut("n", modifiers: [.command, .shift])
    }
}
private struct MenuBarCapture: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @State private var idea = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BrandMark()
            TextField("Capture an idea", text: $idea, axis: .vertical).lineLimit(2...5)
            Button("Save to inbox") {
                if store.saveDraft(idea) != nil { idea = "" }
            }.buttonStyle(.borderedProminent).disabled(idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Divider()
            Button("Open workspace") { openWindow(id: "main") }
        }.padding()
    }
}
#endif
