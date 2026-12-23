import AppIntents
import Foundation

struct CaptureIdeaIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture idea"
    static var description = IntentDescription("Save a thought to your Executive Queer inbox.")
    static var openAppWhenRun = true

    @Parameter(title: "Idea")
    var idea: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try CaptureStaging.save(idea)
        return .result(dialog: "Saved to Executive Queer.")
    }
}

struct ExecutiveQueerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CaptureIdeaIntent(), phrases: ["Capture an idea in \(.applicationName)", "Add a thought to \(.applicationName)"], shortTitle: "Capture idea", systemImageName: "tray")
    }
}
