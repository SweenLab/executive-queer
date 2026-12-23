import Foundation
import UserNotifications

enum TaskNotifications {
    static let preference = "notifyWhenSyncedTaskCompletes"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: preference) }
    static func configure(_ enabled: Bool) async throws -> Bool {
        if !enabled { UserDefaults.standard.set(false, forKey: preference); return false }
        let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        UserDefaults.standard.set(allowed, forKey: preference)
        return allowed
    }
    static func reportCompletion(title: String, identifier: String) async {
        guard enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Task completed"
        content.body = identifier + " · " + title
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
