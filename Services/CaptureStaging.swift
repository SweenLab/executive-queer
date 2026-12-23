import Foundation

/// Each capture is its own atomic file: extensions and the app never rewrite a shared list.
enum CaptureStaging {
    static let group = "group.org.sweenlab.executive-queer"
    static func directory(shared: Bool = true) throws -> URL {
        let base: URL
        if shared, let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) { base = container }
        else {
            base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appendingPathComponent("ExecutiveQueer", isDirectory: true)
        }
        let directory = base.appendingPathComponent("Incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    static func save(_ text: String, requireGroup: Bool = false) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if requireGroup && FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) == nil {
            throw NSError(domain: "ExecutiveQueer", code: 1, userInfo: [NSLocalizedDescriptionKey: "The shared app container is unavailable. Check app signing."])
        }
        let file = try directory().appendingPathComponent(UUID().uuidString + ".txt")
        try Data(trimmed.utf8).write(to: file, options: .atomic)
    }
    static func incoming() -> [(URL, String)] {
        let dirs = Set([try? directory(), try? directory(shared: false)].compactMap { $0 })
        return dirs.flatMap { dir in
            (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?.compactMap { url in
                guard url.pathExtension == "txt", let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
                return (url, text)
            } ?? []
        }
    }
}
