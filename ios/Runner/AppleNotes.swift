import AppIntents
import Foundation

#if os(iOS)
  import Flutter
#else
  import FlutterMacOS
#endif

/// Apple offers no API for reading Notes. On macOS NotesReader reads them all;
/// elsewhere they arrive from a Shortcut that runs ImportNoteIntent. Each of those waits as one file until
/// lib/services/apple_notes_service.dart has stored it. Shared by iOS and macOS.
final class AppleNotes {
  private static var channel: FlutterMethodChannel?
  private static let queue = DispatchQueue(label: "taskera.notes")

  static func register(_ messenger: FlutterBinaryMessenger) {
    let c = FlutterMethodChannel(name: "taskera/apple_notes", binaryMessenger: messenger)
    channel = c
    c.setMethodCallHandler { call, result in
      #if os(macOS)
        if call.method == "readAll" {
          // Unasked, never prompt and never launch Notes.
          if call.arguments as? Bool == true, !NotesReader.isInstalled || !NotesReader.notesIsOpen {
            return result(nil)
          }
          return NotesReader.readAll { r in
            DispatchQueue.main.async {
              switch r {
              case .success(let notes): result(notes)
              case .failure(let e):
                let f = e as? NotesReader.Failure
                result(FlutterError(code: f?.code ?? "failed", message: f?.message ?? e.localizedDescription, details: nil))
              }
            }
          }
        }
      #endif
      queue.async {
        var reply: Any?
        do {
          switch call.method {
          case "pending": reply = try pending()
          case "done":
            for name in call.arguments as? [String] ?? [] {
              try? FileManager.default.removeItem(at: try folder().appendingPathComponent(name))
            }
          default: reply = FlutterMethodNotImplemented
          }
        } catch {
          reply = FlutterError(code: "failed", message: error.localizedDescription, details: nil)
        }
        DispatchQueue.main.async { result(reply) }
      }
    }
  }

  private static func folder() throws -> URL {
    let url = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
    ).appendingPathComponent("AppleNotesInbox", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  static func add(title: String, body: String, created: Date) throws {
    try queue.sync {
      let data = try JSONSerialization.data(withJSONObject: [
        "title": title, "body": body, "created": Int(created.timeIntervalSince1970),
      ])
      // Names sort in arrival order, so a later version of a note wins.
      let name = String(format: "%015.0f-", Date().timeIntervalSince1970 * 1000) + UUID().uuidString + ".json"
      try data.write(to: try folder().appendingPathComponent(name), options: .atomic)
    }
    DispatchQueue.main.async { channel?.invokeMethod("changed", arguments: nil) }
  }

  private static func pending() throws -> [[String: Any]] {
    let dir = try folder()
    let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
      .filter { $0.hasSuffix(".json") }.sorted().prefix(200)
    return names.compactMap { name -> [String: Any]? in
      let url = dir.appendingPathComponent(name)
      guard let data = try? Data(contentsOf: url),
        var note = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
      else { return nil }
      note["file"] = name
      return note
    }
  }
}

@available(iOS 16.0, macOS 13.0, *)
struct ImportNoteIntent: AppIntent {
  static var title: LocalizedStringResource = "Import Note"
  static var description = IntentDescription("Copies a note into TaskEra. Importing it again updates the copy.")

  @Parameter(title: "Title") var noteTitle: String
  @Parameter(title: "Text") var text: String
  @Parameter(title: "Created") var created: Date

  static var parameterSummary: some ParameterSummary {
    Summary("Import \(\.$noteTitle) with \(\.$text) created \(\.$created)")
  }

  func perform() async throws -> some IntentResult {
    try AppleNotes.add(title: noteTitle, body: text, created: created)
    return .result()
  }
}
