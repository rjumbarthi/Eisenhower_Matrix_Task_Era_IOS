import AppIntents
import Foundation

#if os(iOS)
  import Flutter
  import UIKit
#else
  import AppKit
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

  /// [copy]: 1, or 2 and up for further notes of the same name in one import.
  static func add(title: String, body: String, created: Date?, copy: Int = 1) throws {
    try queue.sync {
      let data = try JSONSerialization.data(withJSONObject: [
        "title": title, "body": body, "created": Int(created?.timeIntervalSince1970 ?? 0),
        "copy": copy,
      ])
      // Names sort in arrival order, so a later version of a note wins.
      let name = String(format: "%015.0f-", Date().timeIntervalSince1970 * 1000) + UUID().uuidString + ".json"
      try data.write(to: try folder().appendingPathComponent(name), options: .atomic)
    }
    DispatchQueue.main.async { channel?.invokeMethod("changed", arguments: nil) }
  }

  /// Notes the Share extension left in the App Group move into the inbox.
  private static func drainShared(into dir: URL) {
    #if os(iOS)
    let fm = FileManager.default
    guard let shared = fm.containerURL(forSecurityApplicationGroupIdentifier: "group.com.port443.kaal")?
      .appendingPathComponent("ShareInbox", isDirectory: true),
      let names = try? fm.contentsOfDirectory(atPath: shared.path) else { return }
    for name in names.sorted() where name.hasSuffix(".json") {
      let stamp = String(format: "%015.0f-", Date().timeIntervalSince1970 * 1000)
      try? fm.moveItem(at: shared.appendingPathComponent(name), to: dir.appendingPathComponent(stamp + name))
    }
    #endif
  }

  private static func pending() throws -> [[String: Any]] {
    let dir = try folder()
    drainShared(into: dir)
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

/// The whole library in one action: Find Notes > Import Apple Notes.
/// Files, because Shortcuts joins a list into one when a parameter is text.
@available(iOS 16.0, macOS 13.0, *)
struct ImportAppleNotesIntent: AppIntent {
  static var title: LocalizedStringResource = "Import Apple Notes"
  static var description = IntentDescription(
    "Copies notes into TaskEra. Give it the result of Find Notes. Importing again updates the copies.")

  @Parameter(
    title: "Notes", supportedTypeIdentifiers: ["public.plain-text"],
    inputConnectionBehavior: .connectToPreviousIntentResult)
  var notes: [IntentFile]

  static var parameterSummary: some ParameterSummary {
    Summary("Import \(\.$notes) into TaskEra")
  }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    var copies: [String: Int] = [:]
    var sent = 0
    var titlesOnly = 0
    for note in notes {
      let name = (note.filename as NSString).deletingPathExtension
      let text = Self.text(note.data).trimmingCharacters(in: .whitespacesAndNewlines)
      let first = text.components(separatedBy: .newlines)[0].trimmingCharacters(in: .whitespaces)
      let title = first.isEmpty ? name : first
      guard !title.isEmpty else { continue }
      if text == first { titlesOnly += 1 }
      copies[title, default: 0] += 1
      try AppleNotes.add(title: title, body: text, created: nil, copy: copies[title] ?? 1)
      sent += 1
    }
    if sent == 0 {
      return .result(dialog: "No notes arrived. Check that Find Notes comes just before this action and finds notes.")
    }
    if titlesOnly == sent {
      return .result(dialog: "\(sent) notes arrived, but only their titles. Tap Notes in this action and choose Body.")
    }
    return .result(dialog: "\(sent) notes sent to TaskEra.")
  }

  private static func text(_ data: Data) -> String {
    if data.starts(with: Data("{\\rtf".utf8)),
      let rtf = try? NSAttributedString(
        data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
    {
      return rtf.string
    }
    return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? ""
  }
}
