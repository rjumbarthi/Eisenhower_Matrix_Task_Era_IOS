#if os(iOS)
import ActivityKit
#endif
import AppIntents
import Foundation
import WidgetKit

// Compiled into BOTH the Runner and DtnWidget targets, on iOS and macOS: an intent that opens the
// app, or runs inside it, must exist in the app target too.
// Keys mirror dtn_widget_bridge.dart and matrix_widget_bridge.dart.

struct WidgetTask: Codable, Identifiable {
    let id: Int
    let title: String
    let q: Int
}

/// A task, or a calendar event (q == 0, negative id).
struct BoardTask: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let q: Int
    var done: Bool
    let due: String? // local day, yyyy-MM-dd
    var min: Int?    // minute of day, when timed
    var invite: Bool?
}

struct BoardHabit: Codable, Identifiable, Hashable {
    let id: Int
    let emoji: String
    let name: String
    let label: String
    let color: Int // ARGB
    let streak: String
    var fill: Int  // days checked of the last 7
    var done: Bool // on Board.habitDate
    var bars: [Int]? // a day each, today last: 0 missed, 1 done, 2 skipped
    var min: Int?
}

struct BoardListItem: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    var done: Bool
}

struct BoardList: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let emoji: String
    var items: [BoardListItem]
}

/// The app's Settings > Display.
struct Look: Codable, Hashable {
    var theme = 3 // 0 dark, 1 light, 2 glass, 3 system
    var font = ""
    var accent = 0xFF0A84FF
    // Settings > Display > Home screen widgets. Optional: absent in boards an older app wrote.
    var glass: Bool? = nil   // true: translucent, follows the phone's light/dark mode
    var opacity: Double? = nil
    var left: Bool? = nil     // left-handed: ticks sit on the left (default right)
}

struct Board: Codable, Hashable {
    var tasks: [BoardTask] = []
    var counts: [Int] = [0, 0, 0, 0]     // open tasks per quadrant, beyond what `tasks` holds
    var doneCounts: [Int] = [0, 0, 0, 0] // completed, all time
    var names: [String] = ["Do", "Schedule", "Delegate", "Eliminate"]
    var days: [String: Int] = [:]        // completions per day this year
    var habits: [BoardHabit] = []
    var habitDate = ""                   // day `habits.done` refers to
    var habitDays: [String] = []         // days this week with any habit checked
    var look = Look()
    var lists: [BoardList]? = nil        // optional: absent until the updated app has run

    func list(_ id: Int?) -> BoardList? {
        let all = lists ?? []
        return all.first { $0.id == id } ?? all.first { $0.items.contains { !$0.done } } ?? all.first
    }

    func done(_ q: Int) -> Int { doneCounts.indices.contains(q - 1) ? doneCounts[q - 1] : 0 }
    func progress(_ q: Int) -> Double {
        let all = done(q) + open(q)
        return all == 0 ? 0 : Double(done(q)) / Double(all)
    }
    /// A check-in counts only for the day it was made.
    func habits(on date: Date) -> [BoardHabit] {
        if habitDate == Board.key(date) { return habits }
        return habits.map { var h = $0; h.done = false; return h }
    }
    /// Consecutive days with a completion, up to today (or yesterday).
    func streak(_ date: Date) -> Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: date), n = 0
        if days[Board.key(day), default: 0] == 0 { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        while days[Board.key(day), default: 0] > 0 {
            n += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return n
    }
    mutating func toggleHabit(_ id: Int, done: Bool) {
        let today = Board.key(Date())
        habits = habits(on: Date())
        habitDate = today
        guard let i = habits.firstIndex(where: { $0.id == id }), habits[i].done != done else { return }
        habits[i].done = done
        if var bars = habits[i].bars, !bars.isEmpty {
            bars[bars.count - 1] = done ? 1 : 0
            habits[i].bars = bars
        }
        habits[i].fill = Swift.min(7, Swift.max(0, habits[i].fill + (done ? 1 : -1)))
        habitDays.removeAll { $0 == today }
        if habits.contains(where: { $0.done }) { habitDays.append(today) }
    }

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
        if q == 0 { return }
        if counts.indices.contains(q - 1) { counts[q - 1] = max(0, counts[q - 1] + (done ? -1 : 1)) }
        if doneCounts.indices.contains(q - 1) { doneCounts[q - 1] = max(0, doneCounts[q - 1] + (done ? 1 : -1)) }
        days[today] = max(0, (days[today] ?? 0) + (done ? 1 : -1))
    }

    /// What one Live Activity shows; its state may not exceed 4 KB.
    func slice(_ quads: [Int]) -> Board {
        var b = Board(counts: counts, doneCounts: doneCounts, names: names, look: look)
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
        b.lists = [BoardList(id: 1, title: "Grocery Shopping", emoji: "🛒", items: [
            BoardListItem(id: 1, title: "Milk", done: false), BoardListItem(id: 2, title: "Eggs", done: false),
            BoardListItem(id: 3, title: "Bread", done: true), BoardListItem(id: 4, title: "Fruit", done: false),
        ])]
        b.doneCounts = [3, 4, 1, 1]
        b.habitDate = today
        b.habitDays = [today]
        b.habits = [
            BoardHabit(id: 1, emoji: "🏃", name: "Gym workout", label: "Mon · Wed · Fri", color: 0xFF7FBA00, streak: "🔥 4d", fill: 4, done: true),
            BoardHabit(id: 2, emoji: "✍️", name: "Journaling", label: "Daily · 15 min", color: 0xFF0A84FF, streak: "🔥 2d", fill: 5, done: false),
            BoardHabit(id: 3, emoji: "📚", name: "Read 30 min", label: "Daily", color: 0xFFFFB900, streak: "🔥 6d", fill: 6, done: false),
        ]
        return b
    }
}

enum WidgetStore {
    #if os(macOS)
    // A team-prefixed group: macOS may refuse "group." ones to an extension.
    static let suite = "3DNDH5L226.com.port443.kaal"
    #else
    static let suite = "group.com.port443.kaal"
    #endif
    static let defaults = UserDefaults(suiteName: suite)

    static var tasks: [WidgetTask] {
        get { read("dtn_tasks") ?? [] }
        set { write("dtn_tasks", newValue) }
    }
    static var board: Board {
        get {
            var b: Board = read("w_board") ?? Board()
            let ticked = Set(eventsDone)
            for i in b.tasks.indices where b.tasks[i].q == 0 { b.tasks[i].done = ticked.contains(b.tasks[i].id) }
            return b
        }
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
        #if os(macOS)
        // The Mac app is often running behind other windows: tell it now.
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(suite), object: nil, userInfo: nil, deliverImmediately: true)
        #endif
    }

    /// Events have no done state in the app, so their ticks live here.
    private static var eventsDone: [Int] { read("w_events_done") ?? [] }

    static func setDone(_ id: Int, _ done: Bool) {
        if id < 0 {
            let others = eventsDone.filter { $0 != id }
            write("w_events_done", Array((done ? others + [id] : others).suffix(300)))
            return
        }
        enqueue("\(done ? "done" : "undone"):\(id)")
        var b = board
        b.toggle(id, done: done)
        board = b
        if done, tasks.contains(where: { $0.id == id }) {
            tasks.removeAll { $0.id == id }
            count -= 1
        }
    }

    static func setHabit(_ id: Int, _ done: Bool) {
        // Carries the day: the app may only apply it tomorrow.
        enqueue((done ? "hdone" : "hundone") + Board.key(Date()).replacingOccurrences(of: "-", with: "") + ":\(id)")
        var b = board
        b.toggleHabit(id, done: done)
        board = b
    }

    static func setListItem(_ id: Int, _ done: Bool) {
        enqueue((done ? "ldone" : "lundone") + ":\(id)")
        var b = board
        var lists = b.lists ?? []
        for l in lists.indices {
            for i in lists[l].items.indices where lists[l].items[i].id == id { lists[l].items[i].done = done }
        }
        b.lists = lists
        board = b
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

#if os(iOS)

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

#endif

// MARK: - Intents

@available(iOS 17.0, macOS 14.0, *)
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

@available(iOS 17.0, macOS 14.0, *)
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

#if os(iOS)
/// Same, from the Live Activity: runs in the app, which may update activities.
@available(iOS 17.0, macOS 14.0, *)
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
#endif

@available(iOS 17.0, macOS 14.0, *)
struct ToggleHabitIntent: AppIntent {
    static var title: LocalizedStringResource = "Check in habit"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitId: Int
    @Parameter(title: "Done") var done: Bool

    init() {}
    init(habitId: Int, done: Bool) {
        self.habitId = habitId
        self.done = done
    }

    func perform() async throws -> some IntentResult {
        WidgetStore.setHabit(habitId, done)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

@available(iOS 17.0, macOS 14.0, *)
struct ToggleListItemIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle checklist item"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Item") var itemId: Int
    @Parameter(title: "Done") var done: Bool

    init() {}
    init(itemId: Int, done: Bool) {
        self.itemId = itemId
        self.done = done
    }

    func perform() async throws -> some IntentResult {
        WidgetStore.setListItem(itemId, done)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

@available(iOS 17.0, macOS 14.0, *)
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

@available(iOS 17.0, macOS 14.0, *)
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
