import AppIntents
import Foundation
import WidgetKit

// Compiled into BOTH the Runner and DtnWidget targets: the intent that opens
// the app must exist in the app target, or its button does nothing.
// Keys mirror lib/services/dtn_widget_bridge.dart.

struct WidgetTask: Codable, Identifiable {
    let id: Int
    let title: String
    let q: Int
}

enum WidgetStore {
    static let defaults = UserDefaults(suiteName: "group.com.port443.kaal")

    static var tasks: [WidgetTask] {
        get {
            guard let json = defaults?.string(forKey: "dtn_tasks")?.data(using: .utf8) else { return [] }
            return (try? JSONDecoder().decode([WidgetTask].self, from: json)) ?? []
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults?.set(String(decoding: data, as: UTF8.self), forKey: "dtn_tasks")
        }
    }

    static var count: Int {
        get { Int(defaults?.string(forKey: "dtn_count") ?? "") ?? tasks.count }
        set { defaults?.set(String(max(0, newValue)), forKey: "dtn_count") }
    }

    /// Queues an action ("done:12", "start:12", "add:0") the app applies when it next runs.
    static func enqueue(_ action: String) {
        let queued = defaults?.string(forKey: "dtn_actions") ?? ""
        defaults?.set(queued.isEmpty ? action : queued + "," + action, forKey: "dtn_actions")
    }
}

@available(iOS 17.0, *)
struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete task"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Task") var taskId: Int

    init() {}
    init(taskId: Int) { self.taskId = taskId }

    func perform() async throws -> some IntentResult {
        WidgetStore.enqueue("done:\(taskId)")
        WidgetStore.tasks.removeAll { $0.id == taskId }
        WidgetStore.count -= 1
        return .result() // WidgetKit reloads the timeline after a widget intent
    }
}

@available(iOS 17.0, *)
struct OpenActionIntent: AppIntent {
    static var title: LocalizedStringResource = "Open TaskEra"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Action") var action: String

    init() {}
    init(action: String) { self.action = action }

    func perform() async throws -> some IntentResult {
        WidgetStore.enqueue(action)
        return .result()
    }
}
