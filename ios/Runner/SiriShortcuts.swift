import AppIntents
import Foundation
import WidgetKit

// "Hey Siri, add a task in TaskEra". App target only. Writes go through the same
// App Group store the widgets use; lib/services/dtn_controller.dart applies them
// the next time the app is open.

@available(iOS 17.0, *)
struct SiriAddTaskIntent: AppIntent {
  static var title: LocalizedStringResource = "Add task"

  @Parameter(title: "Task", requestValueDialog: "What's the task?") var taskTitle: String

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else { throw $taskTitle.needsValueError("What's the task?") }
    var inbox = [String]()
    if let data = WidgetStore.defaults?.string(forKey: "voice_inbox")?.data(using: .utf8) {
      inbox = (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }
    inbox.append(title)
    let data = try JSONEncoder().encode(inbox)
    WidgetStore.defaults?.set(String(decoding: data, as: UTF8.self), forKey: "voice_inbox")
    return .result(dialog: "Added \(title).")
  }
}

@available(iOS 17.0, *)
struct SiriNextTaskIntent: AppIntent {
  static var title: LocalizedStringResource = "What's next"

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let top = WidgetStore.tasks.prefix(3).map(\.title)
    if top.isEmpty { return .result(dialog: "Nothing is queued.") }
    return .result(dialog: "Next up: \(top.joined(separator: ", ")).")
  }
}

@available(iOS 17.0, *)
struct HabitEntity: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Habit"
  static var defaultQuery = HabitQuery()

  let id: Int
  let name: String
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

@available(iOS 17.0, *)
struct HabitQuery: EntityStringQuery {
  private var all: [HabitEntity] { WidgetStore.board.habits.map { HabitEntity(id: $0.id, name: $0.name) } }
  func entities(for identifiers: [Int]) async throws -> [HabitEntity] { all.filter { identifiers.contains($0.id) } }
  func entities(matching string: String) async throws -> [HabitEntity] {
    all.filter { $0.name.localizedCaseInsensitiveContains(string) }
  }
  func suggestedEntities() async throws -> [HabitEntity] { all }
}

@available(iOS 17.0, *)
struct SiriCheckHabitIntent: AppIntent {
  static var title: LocalizedStringResource = "Check in habit"

  @Parameter(title: "Habit", requestValueDialog: "Which habit?") var habit: HabitEntity

  func perform() async throws -> some IntentResult & ProvidesDialog {
    WidgetStore.setHabit(habit.id, true)
    WidgetCenter.shared.reloadAllTimelines()
    return .result(dialog: "Checked in \(habit.name).")
  }
}

@available(iOS 17.0, *)
struct SiriStartFocusIntent: AppIntent {
  static var title: LocalizedStringResource = "Start focus"
  static var openAppWhenRun: Bool { true }

  func perform() async throws -> some IntentResult {
    WidgetStore.enqueue("focus:0")
    return .result()
  }
}

@available(iOS 17.0, *)
struct TaskEraShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SiriAddTaskIntent(),
      phrases: ["Add a task in \(.applicationName)", "Add a task to \(.applicationName)", "New \(.applicationName) task"],
      shortTitle: "Add task", systemImageName: "plus.circle")
    AppShortcut(
      intent: SiriNextTaskIntent(),
      phrases: ["What's next in \(.applicationName)", "What should I do in \(.applicationName)"],
      shortTitle: "What's next", systemImageName: "list.bullet")
    AppShortcut(
      intent: SiriCheckHabitIntent(),
      phrases: ["Check in a habit in \(.applicationName)", "Log a habit in \(.applicationName)"],
      shortTitle: "Check in habit", systemImageName: "checkmark.circle")
    AppShortcut(
      intent: SiriStartFocusIntent(),
      phrases: ["Start focus in \(.applicationName)", "Start a focus session in \(.applicationName)"],
      shortTitle: "Start focus", systemImageName: "timer")
  }
}
