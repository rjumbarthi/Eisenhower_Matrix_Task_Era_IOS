import Cocoa

/// Reads all of Apple Notes. Apple has no Notes API and the sandbox blocks
/// scripting other apps, except by a script the user has put in this app's
/// scripts folder (NSUserAppleScriptTask).
enum NotesReader {
  struct Failure: Error {
    let code: String
    let message: String
  }

  // Bump when ReadNotes.applescript changes: the app cannot rewrite it.
  private static let file = "TaskEra Notes 1.applescript"

  private static func folder() throws -> URL {
    try FileManager.default.url(
      for: .applicationScriptsDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
  }
  static var isInstalled: Bool {
    guard let url = try? folder().appendingPathComponent(file) else { return false }
    return FileManager.default.fileExists(atPath: url.path)
  }
  static var notesIsOpen: Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Notes").isEmpty
  }

  /// Asks the user to allow the script, once. Main thread.
  private static func install() throws {
    guard let source = Bundle.main.url(forResource: "ReadNotes", withExtension: "applescript") else {
      throw Failure(code: "failed", message: "TaskEra's notes script is missing.")
    }
    let dir = try folder()
    let panel = NSOpenPanel()
    panel.directoryURL = dir
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = false
    panel.prompt = "Allow"
    panel.message = "Click Allow to let TaskEra read your Apple notes. This folder is already the right one."
    guard panel.runModal() == .OK, let chosen = panel.url else {
      throw Failure(code: "cancelled", message: "")
    }
    guard chosen.standardizedFileURL.path == dir.standardizedFileURL.path else {
      throw Failure(code: "failed", message: "Please click Allow without choosing another folder.")
    }
    try Data(contentsOf: source).write(to: chosen.appendingPathComponent(file))
  }

  /// Every note, as `importAppleNotes` in Dart expects. Main thread.
  static func readAll(_ done: @escaping (Result<[[String: Any]], Error>) -> Void) {
    do {
      if !isInstalled { try install() }
      let task = try NSUserAppleScriptTask(url: try folder().appendingPathComponent(file))
      task.execute(withAppleEvent: nil) { reply, error in
        _ = task // alive until it has finished
        if let error = error as NSError? {
          // -1743: the user said no to "TaskEra wants to control Notes".
          let denied = "\(error) \(error.userInfo)".contains("-1743")
          done(.failure(Failure(
            code: denied ? "denied" : "failed",
            message: denied
              ? "Turn on Notes for TaskEra in System Settings › Privacy & Security › Automation, then try again."
              : "\(error.localizedDescription) (\(error.domain) \(error.code))")))
        } else {
          done(.success(parse(reply)))
        }
      }
    } catch {
      done(.failure(error))
    }
  }

  private static func items(_ d: NSAppleEventDescriptor?) -> [NSAppleEventDescriptor] {
    guard let d = d, d.numberOfItems > 0 else { return [] }
    return (1...d.numberOfItems).compactMap { d.atIndex($0) }
  }

  private static func parse(_ reply: NSAppleEventDescriptor?) -> [[String: Any]] {
    var notes: [String: [String: Any]] = [:] // by id: a folder may be listed twice
    for f in items(reply) {
      let col = (1...5).map { items(f.atIndex($0)) }
      let count = col.map { $0.count }.min() ?? 0
      for k in 0..<count {
        // A locked note has no readable text.
        guard let id = col[0][k].stringValue, !col[4][k].booleanValue else { continue }
        notes[id] = [
          "uid": id,
          "title": col[1][k].stringValue ?? "",
          "body": col[2][k].stringValue ?? "",
          "created": Int(col[3][k].dateValue?.timeIntervalSince1970 ?? 0),
        ]
      }
    }
    return notes.keys.sorted().compactMap { notes[$0] }
  }
}
