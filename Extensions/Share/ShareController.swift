import UIKit
import Social
import UniformTypeIdentifiers

final class ShareController: SLComposeServiceViewController {
    override func isContentValid() -> Bool { true }
    override func configurationItems() -> [Any]! { [] }
    override func didSelectPost() {
        let original = contentText ?? ""
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        Task { @MainActor in
            var lines = [original]
            for provider in providers {
                for type in [UTType.url.identifier, UTType.plainText.identifier] where provider.hasItemConformingToTypeIdentifier(type) {
                    if let item = try? await load(provider, type: type) { lines.append(item); break }
                }
            }
            do {
                let text = lines.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: "\n\n")
                guard !text.isEmpty else { throw NSError(domain: "ExecutiveQueer", code: 2, userInfo: [NSLocalizedDescriptionKey: "Nothing to capture."]) }
                try CaptureStaging.save(text, requireGroup: true)
                extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
            } catch {
                let alert = UIAlertController(title: "Couldn't save capture", message: error.localizedDescription, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in self?.extensionContext?.cancelRequest(withError: error) })
                present(alert, animated: true)
            }
        }
    }
    private func load(_ provider: NSItemProvider, type: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, error in
                if let error { continuation.resume(throwing: error) }
                else if let url = item as? URL { continuation.resume(returning: url.absoluteString) }
                else if let string = item as? String { continuation.resume(returning: string) }
                else { continuation.resume(returning: "") }
            }
        }
    }
}
