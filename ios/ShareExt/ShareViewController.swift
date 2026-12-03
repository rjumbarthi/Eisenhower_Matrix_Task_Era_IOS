import UIKit
import UniformTypeIdentifiers

/// "Share → TaskEra" from Notes (or any app): drops the shared text into the
/// App Group inbox. The app moves it into AppleNotesInbox the next time it opens.
final class ShareViewController: UIViewController {
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    let providers = (extensionContext?.inputItems as? [NSExtensionItem])?
      .flatMap { $0.attachments ?? [] } ?? []
    guard let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) })
    else { return done() }
    p.loadItem(forTypeIdentifier: UTType.plainText.identifier) { item, _ in
      if let text = (item as? String) ?? (item as? URL).flatMap({ try? String(contentsOf: $0) }) {
        Self.save(text)
      }
      DispatchQueue.main.async { self.done() }
    }
  }

  private func done() { extensionContext?.completeRequest(returningItems: nil) }

  private static func save(_ text: String) {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty,
      let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.port443.kaal")?
        .appendingPathComponent("ShareInbox", isDirectory: true),
      (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil,
      let data = try? JSONSerialization.data(withJSONObject: [
        "title": text.split(separator: "\n").first.map(String.init) ?? "", "body": text,
      ])
    else { return }
    try? data.write(to: dir.appendingPathComponent(UUID().uuidString + ".json"), options: .atomic)
  }
}
