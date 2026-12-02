import ActivityKit
import AppIntents
import Foundation
import WidgetKit

// Compiled into BOTH the Runner and DtnWidget targets: an intent that opens the
// app, or runs inside it, must exist in the app target too.
// Keys mirror dtn_widget_bridge.dart and matrix_widget_bridge.dart.

struct WidgetTask: Codable, Identifiable {
    let id: Int
    let title: String
    let q: Int
}

/// A task, or a calendar event (q == 0, negative id, not completable).
struct BoardTask: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let q: Int
    var done: Bool
    let due: String? // local day, yyyy-MM-dd
}

struct Board: Codable, Hashable {
    var tasks: [BoardTask] = []
    var counts: [Int] = [0, 0, 0, 0] // open tasks per quadrant, beyond what `tasks` holds
    var names: [String] = ["Do", "Schedule", "Delegate", "Eliminate"]
    var days: [String: Int] = [:]    // completions per day
    var missed: [String] = []        // past days with something left undone

    func tasks(in q: Int) -> [BoardTask] {
        let all = tasks.filter { $0.q == q }
        return all.filter { !$0.done } + all.filter { $0.done }
    }
    func open(_ q: Int) -> Int { counts.indices.contains(q - 1) ? counts[q - 1] : 0 }
    var openTotal: Int { counts.reduce(0, +) }
    func name(_ q: Int) -> String { names.indices.contains(q - 1) ? names[q - 1] : "" }
    func items(on day: Date) -> [BoardTask] {
        let key = Board.key(day)
        let all = tasks.filter { $0.due == key }
        return all.filter { !$0.done } + all.filter { $0.done }
    }

    mutating func toggle(_ id: Int, done: Bool) {
        guard let i = tasks.firstIndex(where: { $0.id == id }), tasks[i].done != done else { return }
        tasks[i].done = done
        let q = tasks[i].q, today = Board.key(Date())
        if counts.indices.contains(q - 1) { counts[q - 1] = max(0, counts[q - 1] + (done ? -1 : 1)) }
        days[today] = max(0, (days[today] ?? 0) + (done ? 1 : -1))
    }

    /// What one Live Activity shows; its state may not exceed 4 KB.
    func slice(_ quads: [Int]) -> Board {
        var b = Board(counts: counts, names: names)
        for q in quads {
            b.tasks += tasks(in: q).prefix(6).map {
                BoardTask(id: $0.id, title: String($0.title.prefix(40)), q: q, done: $0.done, due: nil)
            }
        }
        return b
    }

    static func key(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static var sample: Board {
        let today = key(Date())
        let titles = [["Finish the proposal", "Call the bank"], ["Plan next week", "Gym"],
                      ["Book a haircut", "Order supplies"], ["Clear old emails", "Sort photos"]]
        var b = Board(counts: [2, 2, 2, 2])
        for (q, list) in titles.enumerated() {
            for (n, t) in list.enumerated() {
                b.tasks.append(BoardTask(id: q * 10 + n + 1, title: t, q: q + 1, done: false, due: n == 0 ? today : nil))
            }
        }
        b.days = [today: 3]
        return b
    }
}

enum WidgetStore {
    static let defaults = UserDefaults(suiteName: "group.com.port443.kaal")

    static var tasks: [WidgetTask] {
        get { read("dtn_tasks") ?? [] }
        set { write("dtn_tasks", newValue) }
    }
    static var board: Board {
        get { read("w_board") ?? Board() }
        set { write("w_board", newValue) }
    }
    static var count: Int {
        get { Int(defaults?.string(forKey: "dtn_count") ?? "") ?? tasks.count }
        set { defaults?.set(String(max(0, newValue)), forKey: "dtn_count") }
    }

    private static func read<T: Decodable>(_ key: String) -> T? {
        guard let json = defaults?.string(forKey: key)?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: json)
    }
    private static func write<T: Encodable>(_ key: String, _ value: T) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults?.set(String(decoding: data, as: UTF8.self), forKey: key)
    }

    /// Queues an action ("done:12", "start:12", "addq:1") the app applies when it next runs.
    static func enqueue(_ action: String) {
        let queued = defaults?.string(forKey: "dtn_actions") ?? ""
        defaults?.set(queued.isEmpty ? action : queued + "," + action, forKey: "dtn_actions")
    }

    static func setDone(_ id: Int, _ done: Bool) {
        enqueue("\(done ? "done" : "undone"):\(id)")
        var b = board
        b.toggle(id, done: done)
        board = b
        if done, tasks.contains(where: { $0.id == id }) {
            tasks.removeAll { $0.id == id }
            count -= 1
        }
    }

    /// Weeks/months paged in a calendar widget; returns to now the next day.
    static func offset(_ scope: String) -> Int {
        let p = (defaults?.string(forKey: "w_off_" + scope) ?? "").split(separator: "|")
        return p.count == 2 && p[0] == Board.key(Date()) ? Int(p[1]) ?? 0 : 0
    }
    static func shift(_ scope: String, by step: Int) {
        defaults?.set("\(Board.key(Date()))|\(offset(scope) + step)", forKey: "w_off_" + scope)
    }
}

// MARK: - Live Activity

@available(iOS 16.2, *)
struct MatrixAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable { var board: Board }
    let firstQuad: Int // 1 or 3
}

@available(iOS 16.2, *)
enum LiveMatrix {
    private static func content(_ first: Int) -> ActivityContent<MatrixAttributes.ContentState> {
        ActivityContent(state: .init(board: WidgetStore.board.slice([first, first + 1])), staleDate: nil)
    }
    static var isOn: Bool { !Activity<MatrixAttributes>.activities.isEmpty }

    static func start() async throws {
        await stop()
        // Started last shows first.
        for first in [3, 1] {
            _ = try Activity.request(attributes: MatrixAttributes(firstQuad: first), content: content(first), pushType: nil)
        }
    }
    static func stop() async {
        for a in Activity<MatrixAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }
    static func refresh() async {
        for a in Activity<MatrixAttributes>.activities { await a.update(content(a.attributes.firstQuad)) }
    }
}

// MARK: - Intents

@available(iOS 17.0, *)
struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete task"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Task") var taskId: Int

    init() {}
    init(taskId: Int) { self.taskId = taskId }

    func perform() async throws -> some IntentResult {
        WidgetStore.setDone(taskId, true)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

@available(iOS 17.0, *)
struct ToggleTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle task"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Task") var taskId: Int
    @Parameter(title: "Done") var done: Bool

    init() {}
    init(taskId: Int, done: Bool) {
        self.taskId = taskId
        self.done = done
    }

    func perform() async throws -> some IntentResult {
        WidgetStore.setDone(taskId, done)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Same, from the Live Activity: runs in the app, which may update activities.
@available(iOS 17.0, *)
struct LiveToggleIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Toggle task"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Task") var taskId: Int
    @Parameter(title: "Done") var done: Bool

    init() {}
    init(taskId: Int, done: Bool) {
        self.taskId = taskId
        self.done = done
    }

    func perform() async throws -> some IntentResult {
        WidgetStore.setDone(taskId, done)
        await LiveMatrix.refresh()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

@available(iOS 17.0, *)
struct ShiftCalendarIntent: AppIntent {
    static var title: LocalizedStringResource = "Change dates"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Scope") var scope: String
    @Parameter(title: "Step") var step: Int

    init() {}
    init(scope: String, step: Int) {
        self.scope = scope
        self.step = step
    }

    func perform() async throws -> some IntentResult {
        WidgetStore.shift(scope, by: step)
        return .result()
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
