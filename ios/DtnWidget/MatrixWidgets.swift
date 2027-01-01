#if os(iOS)
import ActivityKit
#endif
import AppIntents
import CoreText
import SwiftUI
import WidgetKit

// TaskEra's own screens as widgets: matrix, tasks, Today's Plan, habits,
// calendar, progress, quick add, and the Lock Screen Live Matrix.
// Data: WidgetStore.board, written by lib/services/matrix_widget_bridge.dart.
// Buttons need iOS 17; on iOS 16 a tap opens the app.

@main
struct TaskEraWidgets: WidgetBundle {
    init() {
        #if os(macOS)
        // UIAppFonts is iOS only.
        for f in ["CaveatBrush-Regular", "FingerPaint-Regular"] {
            guard let url = Bundle.main.url(forResource: f, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        #endif
    }

    var body: some Widget {
        DtnWidget()
        TodayWidget()
        HabitsWidget()
        TaskListWidget()
        MatrixWidget()
        if #available(iOS 17.0, *) { QuadWidget() }
        if #available(iOS 17.0, *) { ChecklistWidget() }
        MoreWidgets().body
    }
}

// A bundle body holds at most ten widgets.
struct MoreWidgets: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        MonthWidget()
        QuickAddWidget()
        YearWidget()
        #if os(iOS)
        MatrixLiveActivity()
        #endif
    }
}

// MARK: - Look (follows the app's Settings > Display)

extension Color {
    init(argb: Int) {
        self.init(.sRGB, red: Double((argb >> 16) & 0xFF) / 255, green: Double((argb >> 8) & 0xFF) / 255,
                  blue: Double(argb & 0xFF) / 255, opacity: Double((argb >> 24) & 0xFF) / 255)
    }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look() }
extension EnvironmentValues {
    var look: Look {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

private struct AppFont: ViewModifier {
    @Environment(\.look) private var look
    let size: CGFloat
    let weight: Font.Weight
    func body(content: Content) -> some View {
        switch look.font {
        // The brush faces are drawn small and have a single weight.
        case "Caveat Brush": content.font(.custom("CaveatBrush-Regular", fixedSize: size * 1.12))
        case "Finger Paint": content.font(.custom("FingerPaint-Regular", fixedSize: size))
        case "Fraunces": content.font(.system(size: size, weight: weight, design: .serif))
        default: content.font(.system(size: size, weight: weight))
        }
    }
}

/// App theme, font and backdrop around a widget's content.
private struct Chrome: ViewModifier {
    @Environment(\.colorScheme) private var system
    let look: Look

    private var glass: Bool { look.glass ?? true }

    // Always follow the device system appearance — the user's in-app theme is irrelevant for widgets.
    private var scheme: ColorScheme { system }
    private var backdrop: LinearGradient {
        let c: [Color]
        if glass {
            // WidgetKit can't show the wallpaper behind a full-color widget; this keeps the
            // card light and accent-tinted. The Home Screen's Tinted and Clear styles
            // (iOS 18+) replace it with the system's wallpaper glass.
            let o = min(max(look.opacity ?? 0.35, 0), 1)
            let base = scheme == .light ? Color.white : Color.black
            c = [Color(argb: look.accent).opacity(0.12 + 0.2 * (1 - o)), base.opacity(0.4 + 0.6 * o)]
        } else if scheme == .light {
            c = [Color(argb: 0xFFFBFCFF), Color(argb: 0xFFF3F8FF)]
        } else if look.theme == 0 {
            c = [Color(argb: 0xFF0A0A0C), Color(argb: 0xFF0A0A0C)]
        } else {
            c = [Color(argb: 0xFF0D1B33), Color(argb: 0xFF22333B)]
        }
        return LinearGradient(colors: c, startPoint: .top, endPoint: .bottom)
    }
    func body(content: Content) -> some View {
        // Overlay, not a bare frame: a frame grows to fit content taller than the widget and
        // WidgetKit then centers it, cutting off the title at the top. The overlay is pinned
        // to the top-left and any overflow is clipped at the bottom instead.
        let inner = Color.clear
            .overlay(alignment: .topLeading) {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .environment(\.look, look)
                    .environment(\.colorScheme, scheme)
                    .padding(12)
            }
            .clipped()
        if #available(iOS 17.0, *) {
            inner.containerBackground(for: .widget) { backdrop }
        } else {
            inner.background(backdrop)
        }
    }
}

extension View {
    func tx(_ size: CGFloat, _ weight: Font.Weight = .medium) -> some View {
        modifier(AppFont(size: size, weight: weight))
    }
    func chrome(_ look: Look) -> some View { modifier(Chrome(look: look)) }
    /// The app's timeline card: the colour only on its edge.
    func outline(_ tint: Color, radius: CGFloat = 10) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(tint.opacity(0.4), lineWidth: 0.6))
    }
    /// The app's outlined card.
    func card(_ tint: Color, radius: CGFloat = 12) -> some View {
        background(RoundedRectangle(cornerRadius: radius).fill(tint.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(tint.opacity(0.4), lineWidth: 0.6))
    }
}

// MARK: - Timeline

struct BoardEntry: TimelineEntry {
    let date: Date
    let board: Board
    var weekOffset = 0
    var monthOffset = 0
}

struct BoardProvider: TimelineProvider {
    private func read() -> BoardEntry {
        BoardEntry(date: Date(), board: WidgetStore.board,
                   weekOffset: WidgetStore.offset("week"), monthOffset: WidgetStore.offset("month"))
    }
    func placeholder(in context: Context) -> BoardEntry { BoardEntry(date: Date(), board: .sample) }
    func getSnapshot(in context: Context, completion: @escaping (BoardEntry) -> Void) {
        completion(context.isPreview ? BoardEntry(date: Date(), board: .sample) : read())
    }
    // The app reloads on change; midnight moves "today".
    func getTimeline(in context: Context, completion: @escaping (Timeline<BoardEntry>) -> Void) {
        let cal = Calendar.current
        let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date().addingTimeInterval(86400)
        completion(Timeline(entries: [read()], policy: .after(midnight)))
    }
}

// MARK: - Shared pieces

let eventColor = Color(argb: 0xFF0A84FF)
let inviteColor = Color(argb: 0xFFBF5AF2)

extension BoardTask {
    var color: Color { q > 0 ? quadColor(q) : invite == true ? inviteColor : eventColor }
}

private let quadEmoji = ["⚡", "🎯", "🤝", "🗑"]

/// The app's round tinted tick; filled when done.
struct Tick: View {
    let color: Color
    let done: Bool
    var size: CGFloat = 18
    var body: some View {
        ZStack {
            Circle().fill(color.opacity(done ? 1 : 0.1))
            Circle().strokeBorder(color.opacity(0.6), lineWidth: 0.6)
            Image(systemName: "checkmark").font(.system(size: size * 0.45, weight: .semibold))
                .foregroundColor(done ? .white : color.opacity(0.7))
        }
        .frame(width: size, height: size)
    }
}

struct TaskTick: View {
    let id: Int
    let title: String
    let color: Color
    let done: Bool
    var size: CGFloat = 18
    var live = false

    var body: some View {
        let face = Tick(color: color, done: done, size: size).contentShape(Circle())
        if #available(iOS 17.0, *) {
            #if os(iOS)
            if live {
                Button(intent: LiveToggleIntent(taskId: id, done: !done)) { face }
                    .buttonStyle(.plain).accessibilityLabel(label)
            } else {
                Button(intent: ToggleTaskIntent(taskId: id, done: !done)) { face }
                    .buttonStyle(.plain).accessibilityLabel(label)
            }
            #else
            Button(intent: ToggleTaskIntent(taskId: id, done: !done)) { face }
                .buttonStyle(.plain).accessibilityLabel(label)
            #endif
        } else {
            face
        }
    }
    private var label: String { (done ? "Reopen " : "Complete ") + title }
}

struct HabitTick: View {
    let habit: BoardHabit
    var size: CGFloat = 24
    var body: some View {
        let face = Tick(color: Color(argb: habit.color), done: habit.done, size: size).contentShape(Circle())
        if #available(iOS 17.0, *) {
            Button(intent: ToggleHabitIntent(habitId: habit.id, done: !habit.done)) { face }
                .buttonStyle(.plain)
                .accessibilityLabel((habit.done ? "Uncheck " : "Check in ") + habit.name)
        } else {
            face
        }
    }
}

struct TaskRow: View {
    @Environment(\.look) private var look
    let task: BoardTask
    var font: CGFloat = 12
    var live = false
    var body: some View {
        let left = look.left ?? false
        let tick = TaskTick(id: task.id, title: task.title, color: task.color, done: task.done, size: font + 3, live: live)
        HStack(spacing: 6) {
            if left { tick }
            Text(task.title).tx(font).lineLimit(1).strikethrough(task.done)
                .foregroundColor(task.done ? .secondary : .primary)
            Spacer(minLength: 0)
            if task.invite == true {
                Text("Invite").tx(9, .semibold).foregroundColor(task.color)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(RoundedRectangle(cornerRadius: 4).fill(task.color.opacity(0.15)))
            }
            if !left { tick }
        }
    }
}

/// Soft tint and thin rim behind an emoji or icon.
struct Badge<Mark: View>: View {
    let color: Color
    var size: CGFloat = 22
    @ViewBuilder var mark: () -> Mark
    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.12))
            Circle().strokeBorder(color.opacity(0.6), lineWidth: 0.6)
            mark()
        }
        .frame(width: size, height: size)
    }
}

/// One line of the app's day plan: time, a badge joined to its neighbours by a
/// line with a dot at each end of the list, then the details in a bordered card.
struct RailRow<Mark: View, Trailing: View>: View {
    @Environment(\.look) private var look
    let color: Color
    var next: Color? = nil
    var first = false
    var last = false
    var time: String? = nil
    let title: String
    var subtitle: String? = nil
    var done = false
    var bars: BoardHabit? = nil
    var font: CGFloat = 12
    @ViewBuilder var mark: () -> Mark
    @ViewBuilder var trailing: () -> Trailing

    private var end: some View { Circle().fill(color.opacity(0.6)).frame(width: 7, height: 7) }

    var body: some View {
        HStack(spacing: 6) {
            if let time {
                Text(time).tx(9).foregroundColor(.secondary).lineLimit(1)
                    .minimumScaleFactor(0.7).frame(width: 44, alignment: .leading)
            }
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    Rectangle().fill(color.opacity(0.4)).frame(width: 3)
                    if first { end }
                }
                .frame(height: 5)
                Badge(color: color, mark: mark)
                ZStack(alignment: .bottom) {
                    Rectangle()
                        .fill(LinearGradient(colors: [color.opacity(0.4), (next ?? color).opacity(0.4)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 3)
                    if last { end }
                }
                .frame(minHeight: 5, maxHeight: .infinity)
            }
            .frame(width: 22)
            HStack(spacing: 6) {
                if look.left ?? false { trailing() }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).tx(font).lineLimit(1).strikethrough(done)
                        .foregroundColor(done ? .secondary : .primary)
                    if let subtitle { Text(subtitle).tx(9).foregroundColor(.secondary).lineLimit(1) }
                    if let bars { Segments(habit: bars).padding(.top, 2) }
                }
                Spacer(minLength: 0)
                if !(look.left ?? false) { trailing() }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(minHeight: 24)
            .outline(color)
            .padding(.vertical, 2)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension BoardTask {
    var kind: String { q > 0 ? "TASK · Q\(q)" : invite == true ? "Invite" : "Event" }
}

/// Tasks and events down the line.
struct TaskRail: View {
    let tasks: [BoardTask]
    var time = false
    var detail = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(tasks.enumerated()), id: \.element.id) { i, t in
                RailRow(color: t.color, next: i + 1 < tasks.count ? tasks[i + 1].color : nil,
                        first: i == 0, last: i == tasks.count - 1,
                        time: time ? clock(t.min) : nil,
                        title: t.title,
                        subtitle: detail ? t.kind : nil,
                        done: t.done) {
                    Image(systemName: t.q > 0 ? "doc.text" : "calendar")
                        .font(.system(size: 11)).foregroundColor(t.color)
                } trailing: {
                    // Events can't be ticked off.
                    if t.q > 0 { TaskTick(id: t.id, title: t.title, color: t.color, done: t.done, size: 18) }
                }
            }
        }
    }
}

/// Habits down the line; `detail` adds the schedule and the day-by-day bars.
struct HabitRail: View {
    let habits: [BoardHabit]
    var detail = false
    var streak = true

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(habits.enumerated()), id: \.element.id) { i, h in
                RailRow(color: Color(argb: h.color), next: i + 1 < habits.count ? Color(argb: habits[i + 1].color) : nil,
                        first: i == 0, last: i == habits.count - 1,
                        title: h.name,
                        subtitle: detail ? h.label : nil,
                        bars: streak ? h : nil) {
                    Text(h.emoji).font(.system(size: 12))
                } trailing: {
                    HStack(spacing: 5) {
                        if streak { Text(h.streak).tx(10, .semibold).lineLimit(1) }
                        HabitTick(habit: h, size: 18)
                    }
                }
            }
        }
    }
}

func clock(_ min: Int?) -> String {
    guard let min else { return "—" }
    let h = min / 60 % 12 == 0 ? 12 : min / 60 % 12
    return String(format: "%d:%02d %@", h, min % 60, min < 720 ? "AM" : "PM")
}

struct Bar: View {
    let value: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule().fill(color).frame(width: g.size.width * min(1, max(0, value)))
            }
        }
        .frame(height: 3)
    }
}

struct Title: View {
    let text: String
    var trailing = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).tx(16, .bold).lineLimit(1)
            Spacer(minLength: 4)
            Text(trailing).tx(11).foregroundColor(.secondary).lineLimit(1)
        }
    }
}

struct Stat: View {
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 1) {
            Text(value).tx(15, .bold).lineLimit(1)
            Text(label).tx(9).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Matrix

/// Tasks tab: outlined quadrant with dot, count, progress and tickable rows.
struct QuadCard: View {
    let board: Board
    let q: Int
    let rows: Int
    var live = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(quadColor(q)).frame(width: 7, height: 7)
                Text("Q\(q) · \(board.name(q))").tx(12, .bold).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Text("\(board.open(q))").tx(12, .bold)
            }
            Bar(value: board.progress(q), color: quadColor(q)).padding(.bottom, 1)
            ForEach(board.tasks(in: q).prefix(rows)) { TaskRow(task: $0, font: 11.5, live: live) }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(quadColor(q))
    }
}

/// Focus tab: emoji, name, count and progress.
struct QuadSummary: View {
    let board: Board
    let q: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Badge(color: quadColor(q)) { Text(quadEmoji[q - 1]).font(.system(size: 12)) }
                Text("Q\(q) · \(board.name(q))").tx(12, .bold).lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Bar(value: board.progress(q), color: quadColor(q))
                Text("\(board.open(q))").tx(13, .bold)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(quadColor(q))
    }
}

struct MatrixView: View {
    @Environment(\.widgetFamily) private var family
    let board: Board

    @ViewBuilder private func cell(_ q: Int) -> some View {
        if family == .systemSmall {
            VStack(spacing: 2) {
                Text(quadEmoji[q - 1]).font(.system(size: 16))
                Text("\(board.open(q))").tx(15, .bold)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .card(quadColor(q))
        } else if family == .systemMedium {
            QuadSummary(board: board, q: q)
        } else {
            QuadCard(board: board, q: q, rows: 5)
        }
    }
    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) { cell(1); cell(2) }
            HStack(spacing: 7) { cell(3); cell(4) }
        }
    }
}

struct MatrixWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MatrixWidget", provider: BoardProvider()) { entry in
            Surface(kind: .matrix, entry: entry) { MatrixView(board: entry.board) }
        }
        .configurationDisplayName("All Quadrants")
        .description("Your four quadrants. Tick tasks off in the large size.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Single quadrant (touch and hold > Edit Widget to choose)

@available(iOS 17.0, *)
enum QuadChoice: Int, AppEnum {
    case q1 = 1, q2, q3, q4
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Quadrant" }
    static var caseDisplayRepresentations: [QuadChoice: DisplayRepresentation] {
        [.q1: "Q1", .q2: "Q2", .q3: "Q3", .q4: "Q4"]
    }
}

@available(iOS 17.0, *)
struct ChooseQuadIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose quadrant"
    @Parameter(title: "Quadrant", default: .q1) var quad: QuadChoice
}

struct QuadEntry: TimelineEntry {
    let date: Date
    let board: Board
    let q: Int
}

@available(iOS 17.0, *)
struct QuadProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> QuadEntry { QuadEntry(date: Date(), board: .sample, q: 1) }
    func snapshot(for configuration: ChooseQuadIntent, in context: Context) async -> QuadEntry {
        QuadEntry(date: Date(), board: context.isPreview ? .sample : WidgetStore.board, q: configuration.quad.rawValue)
    }
    func timeline(for configuration: ChooseQuadIntent, in context: Context) async -> Timeline<QuadEntry> {
        Timeline(entries: [QuadEntry(date: Date(), board: WidgetStore.board, q: configuration.quad.rawValue)], policy: .never)
    }
}

struct QuadView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuadEntry

    private var header: some View {
        HStack(spacing: 6) {
            Badge(color: quadColor(entry.q)) { Text(quadEmoji[entry.q - 1]).font(.system(size: 12)) }
            Text("Q\(entry.q) · \(entry.board.name(entry.q))").tx(14, .bold).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Text("\(entry.board.open(entry.q))").tx(14, .bold)
        }
    }
    var body: some View {
        #if os(iOS)
        if family == .accessoryRectangular || family == .accessoryCircular || family == .accessoryInline {
            if #available(iOS 17.0, *) { lock.containerBackground(for: .widget) { Color.clear } } else { lock }
        } else { card.chrome(entry.board.look) }
        #else
        card.chrome(entry.board.look)
        #endif
    }

    #if os(iOS)
    @ViewBuilder private var lock: some View {
        let open = entry.board.open(entry.q)
        switch family {
        case .accessoryInline: Text("Q\(entry.q) \(entry.board.name(entry.q)) \(open)")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text("Q\(entry.q)").font(.system(size: 12, weight: .semibold))
                    Text("\(open)").font(.system(size: 18, weight: .bold))
                }
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Q\(entry.q) · \(entry.board.name(entry.q))").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(open)").font(.system(size: 16, weight: .bold))
                }
                ForEach(entry.board.tasks(in: entry.q).filter { !$0.done }.prefix(2)) {
                    Text($0.title).font(.system(size: 15)).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
    #endif

    private var card: some View {
        let tasks = entry.board.tasks(in: entry.q)
        return VStack(alignment: .leading, spacing: 5) {
            header
            Bar(value: entry.board.progress(entry.q), color: quadColor(entry.q)).padding(.bottom, 1)
            if tasks.isEmpty { Text("Nothing queued").tx(13).foregroundColor(.secondary) }
            ForEach(tasks.prefix(family == .systemLarge ? 11 : 4)) { TaskRow(task: $0, font: 13) }
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(quadColor(entry.q), radius: 14)
        .padding(-4) // one card fills the widget
    }
}

@available(iOS 17.0, *)
struct QuadWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "QuadWidget", intent: ChooseQuadIntent.self, provider: QuadProvider()) {
            QuadView(entry: $0)
        }
        .configurationDisplayName("One Quadrant")
        .description("A single quadrant. Choose which in Edit Widget.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Tasks

struct TaskListView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BoardEntry

    var body: some View {
        let board = entry.board
        let open = board.tasks.filter { !$0.done && $0.q > 0 }
        let today = Board.key(entry.date)
        let overdue = open.filter { ($0.due ?? "9") < today }.count
        VStack(alignment: .leading, spacing: 4) {
            if family == .systemSmall {
                Title(text: "Tasks")
                Text("\(board.openTotal) active · \(overdue) overdue").tx(10).foregroundColor(.secondary).lineLimit(1)
            } else {
                HStack(spacing: 0) {
                    Stat(value: "\(open.filter { ($0.due ?? "9") <= today }.count)", label: "Today")
                    Stat(value: "\(board.openTotal)", label: "Active")
                    Stat(value: "\(board.doneCounts.reduce(0, +))", label: "Done")
                    Stat(value: "\(overdue)", label: "Overdue")
                }
                .padding(.vertical, 6)
                .card(.primary)
            }
            if open.isEmpty { Text("Nothing queued").tx(13).foregroundColor(.secondary) }
            TaskRail(tasks: Array(open.prefix(family == .systemLarge ? 7 : 3)), detail: family == .systemLarge)
        }
    }
}

struct TaskListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TaskListWidget", provider: BoardProvider()) { entry in
            Surface(kind: .tasks, entry: entry) { TaskListView(entry: entry) }
        }
        .configurationDisplayName("Tasks")
        .description("Today, active, done and overdue, with your next tasks.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Quick add

struct QuickAddView: View {
    let board: Board

    @ViewBuilder private func tile(_ q: Int) -> some View {
        let face = VStack(spacing: 2) {
            Badge(color: quadColor(q), size: 30) { Text(quadEmoji[q - 1]).font(.system(size: 16)) }
            Text("+ \(board.name(q))").tx(10, .semibold).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card(quadColor(q))
        .contentShape(Rectangle())
        if #available(iOS 17.0, *) {
            Button(intent: OpenActionIntent(action: "addq:\(q)")) { face }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to \(board.name(q))")
        } else {
            face
        }
    }
    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) { tile(1); tile(2) }
            HStack(spacing: 7) { tile(3); tile(4) }
        }
    }
}

struct QuickAddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickAddWidget", provider: BoardProvider()) { entry in
            Surface(kind: .add, entry: entry) { QuickAddView(board: entry.board) }
        }
        .configurationDisplayName("Quick Add")
        .description("Tap a quadrant to add a task to it.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Today's Plan

/// One agenda line: a task, a habit or a calendar event.
struct PlanItem: Identifiable {
    let id: String
    let title: String
    let meta: String
    let min: Int?
    let task: BoardTask?
    let habit: BoardHabit?

}

extension Board {
    /// Same rule as the app's Today's Plan: due today or overdue, plus habits and events, by time.
    func plan(_ date: Date) -> [PlanItem] {
        let today = Board.key(date)
        var out: [PlanItem] = []
        for t in tasks {
            guard let due = t.due, due == today || (t.q > 0 && !t.done && due < today) else { continue }
            let meta = t.q == 0 ? (t.invite == true ? "Invite" : "Event") : "Q\(t.q) · " + (due < today ? "Overdue" : "Today")
            out.append(PlanItem(id: "t\(t.id)", title: t.title, meta: meta, min: t.min, task: t, habit: nil))
        }
        for h in habits(on: date) {
            out.append(PlanItem(id: "h\(h.id)", title: h.name, meta: h.label, min: h.min, task: nil, habit: h))
        }
        func done(_ p: PlanItem) -> Bool { p.task?.done ?? p.habit?.done ?? false }
        let sorted = out.enumerated().sorted {
            ($0.element.min ?? 9999, $0.offset) < ($1.element.min ?? 9999, $1.offset)
        }.map { $0.element }
        return sorted.filter { !done($0) } + sorted.filter { done($0) }
    }
}

struct TodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BoardEntry

    private func color(_ p: PlanItem) -> Color {
        p.task?.color ?? Color(argb: p.habit?.color ?? entry.board.look.accent)
    }

    private func detail(_ p: PlanItem) -> String {
        if let t = p.task, t.q > 0 { return "TASK · " + p.meta }
        return p.meta
    }

    var body: some View {
        let items = entry.board.plan(entry.date)
        let left = items.filter { !($0.task?.done ?? $0.habit?.done ?? false) }.count
        let shown = Array(items.prefix(family == .systemLarge ? 7 : 3))
        VStack(alignment: .leading, spacing: 4) {
            Title(text: "Today's Plan",
                  trailing: family == .systemSmall ? "\(left)" : "\(localized(entry.date, "EEEE").uppercased()) · \(left)")
            if items.isEmpty { Text("Nothing planned").tx(13).foregroundColor(.secondary) }
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                    RailRow(color: color(item), next: i + 1 < shown.count ? color(shown[i + 1]) : nil,
                            first: i == 0, last: i == shown.count - 1,
                            time: family == .systemSmall ? nil : clock(item.min),
                            title: item.title,
                            subtitle: family == .systemLarge ? detail(item) : nil,
                            done: item.task?.done ?? item.habit?.done ?? false) {
                        if let h = item.habit {
                            Text(h.emoji).font(.system(size: 12))
                        } else {
                            Image(systemName: item.task?.q ?? 0 > 0 ? "doc.text" : "calendar")
                                .font(.system(size: 11)).foregroundColor(color(item))
                        }
                    } trailing: {
                        if let h = item.habit {
                            HabitTick(habit: h, size: 18)
                        } else if let t = item.task, t.q > 0 {
                            TaskTick(id: t.id, title: t.title, color: t.color, done: t.done, size: 18)
                        }
                    }
                }
            }
        }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayWidget", provider: BoardProvider()) { entry in
            Surface(kind: .today, entry: entry) { TodayView(entry: entry) }
        }
        .configurationDisplayName("Today's Plan")
        .description("Tasks, habits and events for today, in time order.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Habits

struct Segments: View {
    let habit: BoardHabit
    var body: some View {
        let c = Color(argb: habit.color)
        let bars = habit.bars ?? (0..<7).map { $0 < habit.fill ? 1 : 0 }
        HStack(spacing: bars.count > 12 ? 1.2 : 2) {
            ForEach(0..<max(7, bars.count), id: \.self) { i in
                let b = i < bars.count ? bars[i] : 0
                Capsule().fill(c.opacity(b == 1 ? 1 : b == 2 ? 0.45 : 0.18)).frame(height: 3.5)
            }
        }
    }
}

/// M T W T F S S with the days any habit was checked.
struct HabitWeek: View {
    let board: Board
    let date: Date
    var body: some View {
        var c = Calendar.current
        c.firstWeekday = 2
        let start = c.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let day = c.date(byAdding: .day, value: i, to: start) ?? start
                let done = board.habitDays.contains(Board.key(day))
                VStack(spacing: 2) {
                    Text(c.veryShortStandaloneWeekdaySymbols[(i + 1) % 7]).tx(9)
                        .foregroundColor(c.isDate(day, inSameDayAs: date) ? Color(argb: board.look.accent) : .secondary)
                    ZStack {
                        Circle().fill(quadColor(2).opacity(done ? 0.25 : 0))
                        Circle().strokeBorder(done ? quadColor(2).opacity(0.6) : Color.primary.opacity(0.18), lineWidth: 0.8)
                        if done { Image(systemName: "checkmark").font(.system(size: 8, weight: .semibold)) }
                    }
                    .frame(width: 18, height: 18)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct HabitsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BoardEntry

    var body: some View {
        let habits = entry.board.habits(on: entry.date)
        let done = habits.filter { $0.done }.count
        VStack(alignment: .leading, spacing: 4) {
            Title(text: "Habits", trailing: habits.isEmpty ? "" : "\(done)/\(habits.count)")
            if habits.isEmpty { Text("No habits yet").tx(13).foregroundColor(.secondary) }
            switch family {
            case .systemSmall:
                HabitRail(habits: Array(habits.prefix(3)), streak: false)
            case .systemMedium:
                HabitRail(habits: Array(habits.prefix(3)))
            default:
                HabitWeek(board: entry.board, date: entry.date)
                HabitRail(habits: Array(habits.prefix(5)), detail: true)
            }
        }
    }
}

struct HabitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HabitsWidget", provider: BoardProvider()) { entry in
            Surface(kind: .habits, entry: entry) { HabitsView(entry: entry) }
        }
        .configurationDisplayName("Habits")
        .description("Check in, and see your streaks and week.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Calendar

private let cal = Calendar.current

private func weekStart(_ d: Date) -> Date {
    cal.dateInterval(of: .weekOfYear, for: d)?.start ?? cal.startOfDay(for: d)
}

/// Weeks covering the month; nil = outside it.
private func monthWeeks(_ d: Date) -> [[Date?]] {
    guard let month = cal.dateInterval(of: .month, for: d) else { return [] }
    var weeks: [[Date?]] = []
    var start = weekStart(month.start)
    while start < month.end {
        weeks.append((0..<7).map { i in
            guard let day = cal.date(byAdding: .day, value: i, to: start), day >= month.start, day < month.end else { return nil }
            return day
        })
        guard let next = cal.date(byAdding: .day, value: 7, to: start) else { break }
        start = next
    }
    return weeks
}

private func localized(_ d: Date, _ template: String) -> String {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate(template)
    return f.string(from: d)
}

struct DayCell: View {
    let board: Board
    let day: Date
    let today: Date
    var compact = false

    var body: some View {
        let isToday = cal.isDate(day, inSameDayAs: today)
        // One dot per colour: quadrants, events (5), invites (6).
        let kinds = Array(Set(board.items(on: day).map { $0.q > 0 ? $0.q : ($0.invite == true ? 6 : 5) }).sorted().prefix(4))
        VStack(spacing: 1) {
            Text("\(cal.component(.day, from: day))").tx(compact ? 8.5 : 12, isToday ? .bold : .regular)
                .foregroundColor(isToday ? .white : .primary)
                .frame(width: compact ? 13 : 21, height: compact ? 13 : 21)
                .background(Circle().fill(isToday ? Color(argb: board.look.accent) : Color.clear))
            HStack(spacing: 2) {
                ForEach(kinds, id: \.self) { k in
                    Circle().fill(k == 6 ? inviteColor : k == 5 ? eventColor : quadColor(k))
                        .frame(width: compact ? 2.5 : 4, height: compact ? 2.5 : 4)
                }
            }
            .frame(height: compact ? 2.5 : 4)
        }
        .frame(maxWidth: .infinity)
    }
}

struct WeekdayHeader: View {
    var body: some View {
        let s = cal.shortStandaloneWeekdaySymbols, first = cal.firstWeekday - 1
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                Text(s[(first + i) % 7]).tx(9).foregroundColor(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
            }
        }
    }
}

struct CalendarHeader: View {
    let title: String
    let scope: String

    @ViewBuilder private func arrow(_ step: Int) -> some View {
        if #available(iOS 17.0, *) {
            Button(intent: ShiftCalendarIntent(scope: scope, step: step)) {
                Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.8))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step < 0 ? "Previous" : "Next")
        }
    }
    var body: some View {
        HStack(spacing: 8) {
            Text(title).tx(16, .bold).lineLimit(1)
            Spacer(minLength: 0)
            arrow(-1)
            arrow(1)
        }
    }
}

struct WeekView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BoardEntry
    var body: some View {
        let start = cal.date(byAdding: .day, value: entry.weekOffset * 7, to: weekStart(entry.date)) ?? entry.date
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        // This week shows today; another week shows what it holds.
        let items = entry.weekOffset == 0 ? entry.board.items(on: entry.date) : days.flatMap { entry.board.items(on: $0) }
        VStack(alignment: .leading, spacing: 4) {
            if family == .systemSmall {
                Title(text: localized(entry.date, "EEEd"), trailing: localized(entry.date, "MMM"))
                AgendaRows(items: entry.board.items(on: entry.date), rows: 3)
            } else {
                CalendarHeader(title: localized(start, "MMMMyyyy"), scope: "week")
                WeekdayHeader()
                HStack(spacing: 0) {
                    ForEach(days, id: \.self) { DayCell(board: entry.board, day: $0, today: entry.date) }
                }
                AgendaRows(items: items, rows: family == .systemLarge ? 8 : 2, time: family == .systemLarge)
            }
        }
    }
}

struct AgendaRows: View {
    let items: [BoardTask]
    let rows: Int
    var time = false
    var body: some View {
        if items.isEmpty { Text("Nothing planned").tx(12).foregroundColor(.secondary) }
        TaskRail(tasks: Array(items.prefix(rows)), time: time)
    }
}

struct MonthGrid: View {
    let entry: BoardEntry
    let month: Date
    var compact = false
    var body: some View {
        let weeks = monthWeeks(month)
        VStack(spacing: compact ? 0 : 4) {
            WeekdayHeader()
            ForEach(weeks.indices, id: \.self) { w in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { d in
                        if let day = weeks[w][d] {
                            DayCell(board: entry.board, day: day, today: entry.date, compact: compact)
                        } else {
                            Color.clear.frame(height: compact ? 15 : 26).frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }
}

struct MonthView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BoardEntry
    var body: some View {
        let thisMonth = cal.dateInterval(of: .month, for: entry.date)?.start ?? entry.date
        let month = cal.date(byAdding: .month, value: entry.monthOffset, to: thisMonth) ?? entry.date
        let items = entry.board.items(on: entry.date)
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: 2) {
                Text(localized(entry.date, "MMMMyyyy")).tx(12, .bold).lineLimit(1)
                MonthGrid(entry: entry, month: thisMonth, compact: true)
            }
        case .systemMedium:
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(localized(entry.date, "EEEEMMMd")).tx(13, .bold).lineLimit(1).minimumScaleFactor(0.7)
                    AgendaRows(items: items, rows: 3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(localized(entry.date, "MMMMyyyy")).tx(12, .bold).lineLimit(1)
                    MonthGrid(entry: entry, month: thisMonth, compact: true)
                }
                .frame(maxWidth: .infinity)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                CalendarHeader(title: localized(month, "MMMMyyyy"), scope: "month")
                MonthGrid(entry: entry, month: month)
                VStack(alignment: .leading, spacing: 4) {
                    Text(localized(entry.date, "EEEEMMMMd")).tx(12, .bold).lineLimit(1)
                    AgendaRows(items: items, rows: monthWeeks(month).count > 5 ? 2 : 3, time: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekWidget", provider: BoardProvider()) { entry in
            Surface(kind: .calendar, entry: entry) { WeekView(entry: entry) }
        }
        .configurationDisplayName("Calendar Week")
        .description("Your week, with tasks, events and invites to check off.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

struct MonthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MonthWidget", provider: BoardProvider()) { entry in
            Surface(kind: .calendar, entry: entry) { MonthView(entry: entry) }
        }
        .configurationDisplayName("Calendar Month")
        .description("The month, with today's tasks, events and invites to check off.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Progress

struct YearView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BoardEntry

    private func tile(_ value: String, _ label: String, _ c: Color) -> some View {
        Stat(value: value, label: label).padding(.vertical, 7).card(c)
    }
    var body: some View {
        let b = entry.board
        let week = weekStart(entry.date)
        let thisWeek = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: week) }
            .reduce(0) { $0 + (b.days[Board.key($1)] ?? 0) }
        let total = b.doneCounts.reduce(0, +)
        let streak = tile("\(b.streak(entry.date))🔥", "Streak", quadColor(4))
        let today = tile("\(b.days[Board.key(entry.date)] ?? 0)", "Today", quadColor(2))
        let week7 = tile("\(thisWeek)", "This week", quadColor(3))
        let year = tile("\(b.days.values.reduce(0, +))", "This year", Color(argb: b.look.accent))
        if family == .systemSmall {
            VStack(spacing: 7) {
                HStack(spacing: 7) { streak; today }
                HStack(spacing: 7) { week7; year }
            }
            .frame(maxHeight: .infinity)
        } else {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) { streak; today; week7; year }
            if family == .systemLarge { MonthBars(board: b, date: entry.date) }
            Text("QUADRANT BALANCE").tx(9.5, .semibold).foregroundColor(.secondary)
            GeometryReader { g in
                HStack(spacing: 0) {
                    ForEach(1...4, id: \.self) { q in
                        quadColor(q).frame(width: total == 0 ? 0 : g.size.width * CGFloat(b.done(q)) / CGFloat(total))
                    }
                }
                .frame(width: g.size.width, alignment: .leading)
                .background(Color.primary.opacity(0.12))
                .clipShape(Capsule())
            }
            .frame(height: 8)
            HStack(spacing: 0) {
                ForEach(1...4, id: \.self) { q in
                    HStack(spacing: 4) {
                        Circle().fill(quadColor(q)).frame(width: 6, height: 6)
                        Text("Q\(q) \(total == 0 ? 0 : b.done(q) * 100 / total)%").tx(10).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        }
    }
}

/// Completions per month this year.
struct MonthBars: View {
    let board: Board
    let date: Date
    var body: some View {
        let year = Calendar(identifier: .gregorian).component(.year, from: date)
        let sums = (1...12).map { m -> Int in
            let prefix = String(format: "%04d-%02d-", year, m)
            return board.days.reduce(0) { $1.key.hasPrefix(prefix) ? $0 + $1.value : $0 }
        }
        let top = max(1, sums.max() ?? 1)
        let names = cal.veryShortStandaloneMonthSymbols
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(0..<12, id: \.self) { i in
                VStack(spacing: 3) {
                    GeometryReader { g in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(sums[i] == 0 ? Color.primary.opacity(0.12) : Color(argb: board.look.accent))
                                .frame(height: max(3, g.size.height * CGFloat(sums[i]) / CGFloat(top)))
                        }
                    }
                    Text(i < names.count ? names[i] : "").tx(9).foregroundColor(.secondary)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

struct YearWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "YearWidget", provider: BoardProvider()) { entry in
            Surface(kind: .progress, entry: entry) { YearView(entry: entry) }
        }
        .configurationDisplayName("Progress")
        .description("Your streak, what you've finished, and quadrant balance.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Live Activity

#if os(iOS)
/// Two of these (Q1+Q2, Q3+Q4) form the Live Matrix: one is limited to 160 pt.
struct MatrixLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MatrixAttributes.self) { context in
            let first = context.attributes.firstQuad, board = context.state.board
            HStack(alignment: .top, spacing: 7) {
                QuadCard(board: board, q: first, rows: 5, live: true)
                QuadCard(board: board, q: first + 1, rows: 5, live: true)
            }
            .padding(9)
            .frame(height: 158)
            .environment(\.look, board.look)
            .activityBackgroundTint(Color(argb: 0xFF0D1B33).opacity(0.5))
        } dynamicIsland: { context in
            let first = context.attributes.firstQuad, board = context.state.board
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .top, spacing: 7) {
                        QuadCard(board: board, q: first, rows: 3, live: true)
                        QuadCard(board: board, q: first + 1, rows: 3, live: true)
                    }
                    .environment(\.look, board.look)
                }
            } compactLeading: {
                Text(quadEmoji[first - 1])
            } compactTrailing: {
                Text("\(board.open(first) + board.open(first + 1))")
            } minimal: {
                Text("\(board.open(first) + board.open(first + 1))")
            }
        }
    }
}

#endif

// MARK: - Checklists (touch and hold > Edit Widget to choose)

@available(iOS 17.0, *)
struct ChecklistEntity: AppEntity {
    let id: Int
    let name: String
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Checklist" }
    static var defaultQuery = ChecklistQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

@available(iOS 17.0, *)
struct ChecklistQuery: EntityQuery {
    private var all: [ChecklistEntity] {
        (WidgetStore.board.lists ?? []).map { ChecklistEntity(id: $0.id, name: "\($0.emoji) \($0.title)") }
    }
    func entities(for identifiers: [Int]) async throws -> [ChecklistEntity] {
        all.filter { identifiers.contains($0.id) }
    }
    func suggestedEntities() async throws -> [ChecklistEntity] { all }
}

@available(iOS 17.0, *)
struct ChooseChecklistIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose checklist"
    @Parameter(title: "Checklist") var list: ChecklistEntity?
}

struct ChecklistEntry: TimelineEntry {
    let date: Date
    let look: Look
    let list: BoardList?
}

@available(iOS 17.0, *)
struct ChecklistProvider: AppIntentTimelineProvider {
    private func entry(_ board: Board, _ id: Int?) -> ChecklistEntry {
        ChecklistEntry(date: Date(), look: board.look, list: board.list(id))
    }
    func placeholder(in context: Context) -> ChecklistEntry { entry(.sample, nil) }
    func snapshot(for configuration: ChooseChecklistIntent, in context: Context) async -> ChecklistEntry {
        context.isPreview ? entry(.sample, nil) : entry(WidgetStore.board, configuration.list?.id)
    }
    func timeline(for configuration: ChooseChecklistIntent, in context: Context) async -> Timeline<ChecklistEntry> {
        Timeline(entries: [entry(WidgetStore.board, configuration.list?.id)], policy: .never)
    }
}

@available(iOS 17.0, *)
struct ChecklistView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ChecklistEntry

    private var items: [BoardListItem] {
        let all = entry.list?.items ?? []
        return all
    }
    private var doneCount: Int { items.filter { $0.done }.count }
    private var accent: Color { Color(argb: entry.look.accent) }

    private func toggle<Face: View>(_ item: BoardListItem, @ViewBuilder face: () -> Face) -> some View {
        Button(intent: ToggleListItemIntent(itemId: item.id, done: !item.done)) {
            face().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((item.done ? "Uncheck " : "Check ") + item.title)
    }

    private var home: some View {
        let shown = Array(items.prefix(family == .systemLarge ? 8 : 3))
        return VStack(alignment: .leading, spacing: 4) {
            Title(text: entry.list.map { "\($0.emoji) \($0.title)" } ?? "Checklists",
                  trailing: items.isEmpty ? "" : "\(doneCount)/\(items.count)")
            if !items.isEmpty { Bar(value: Double(doneCount) / Double(items.count), color: accent) }
            if items.isEmpty { Text("No items yet").tx(13).foregroundColor(.secondary) }
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                    toggle(item) {
                        RailRow(color: accent, first: i == 0, last: i == shown.count - 1,
                                title: item.title, done: item.done) {
                            Text("\(i + 1)").tx(10, .semibold).foregroundColor(accent)
                        } trailing: {
                            Tick(color: accent, done: item.done, size: 18)
                        }
                    }
                }
            }
        }
    }

    private var lock: some View {
        VStack(alignment: .leading, spacing: 3) {
            if items.isEmpty { Text("No items yet").font(.system(size: 13, weight: .medium)) }
            ForEach(items.prefix(3)) { item in
                toggle(item) {
                    HStack(spacing: 5) {
                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 13, weight: .semibold))
                        Text(item.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        #if os(iOS)
        if family == .accessoryRectangular {
            lock.containerBackground(for: .widget) { Color.clear }
        } else if family == .accessoryCircular {
            Gauge(value: Double(doneCount), in: 0...Double(max(1, items.count))) {
                Image(systemName: "checklist")
            } currentValueLabel: {
                Text("\(doneCount)/\(items.count)")
            }
            .gaugeStyle(.accessoryCircular)
            .containerBackground(for: .widget) { Color.clear }
        } else if family == .accessoryInline {
            Text("\(entry.list?.title ?? "Checklist") \(doneCount)/\(items.count)")
                .containerBackground(for: .widget) { Color.clear }
        } else {
            home.chrome(entry.look)
        }
        #else
        home.chrome(entry.look)
        #endif
    }
}

@available(iOS 17.0, *)
struct ChecklistWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ChecklistWidget", intent: ChooseChecklistIntent.self, provider: ChecklistProvider()) {
            ChecklistView(entry: $0)
        }
        .configurationDisplayName("Checklist")
        .description("Tick off a checklist. Choose which in Edit Widget.")
        .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.rectangular, .circular, .inline]))
        .contentMarginsDisabled()
    }
}

// MARK: - Lock Screen

enum LockKind { case today, habits, tasks, matrix, calendar, add, progress }

/// Home Screen content in the app's look, or the Lock Screen version of it.
struct Surface<Home: View>: View {
    @Environment(\.widgetFamily) private var family
    let kind: LockKind
    let entry: BoardEntry
    @ViewBuilder let home: () -> Home

    var body: some View {
        #if os(iOS)
        switch family {
        case .accessoryRectangular, .accessoryCircular, .accessoryInline:
            if #available(iOS 17.0, *) {
                LockView(kind: kind, entry: entry).containerBackground(for: .widget) { Color.clear }
            } else {
                LockView(kind: kind, entry: entry)
            }
        default:
            home().chrome(entry.board.look)
        }
        #else
        home().chrome(entry.board.look)
        #endif
    }
}

#if os(iOS)
/// One tickable Lock Screen line.
struct LockRow: View {
    let item: PlanItem
    private var done: Bool { item.task?.done ?? item.habit?.done ?? false }
    /// A habit's streak, or the time of a timed task or event.
    private var trailing: String? {
        if let h = item.habit { return h.streak }
        return item.min != nil ? clock(item.min) : nil
    }
    private var line: some View {
        HStack(spacing: 5) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 15, weight: .semibold))
            Text(item.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
            Spacer(minLength: 0)
            if let t = trailing { Text(t).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
        }
        .contentShape(Rectangle())
    }
    var body: some View {
        if #available(iOS 17.0, *) {
            if let t = item.task {
                Button(intent: ToggleTaskIntent(taskId: t.id, done: !t.done)) { line }.buttonStyle(.plain)
            } else if let h = item.habit {
                Button(intent: ToggleHabitIntent(habitId: h.id, done: !h.done)) { line }.buttonStyle(.plain)
            }
        } else {
            line
        }
    }
}

struct LockView: View {
    @Environment(\.widgetFamily) private var family
    let kind: LockKind
    let entry: BoardEntry

    private var board: Board { entry.board }

    private var items: [PlanItem] {
        switch kind {
        case .today: return board.plan(entry.date)
        case .habits: return board.plan(entry.date).filter { $0.habit != nil }
        case .calendar: return board.plan(entry.date).filter { $0.task?.q == 0 }
        default:
            return board.tasks.filter { $0.q > 0 && !$0.done }.map {
                PlanItem(id: "t\($0.id)", title: $0.title, meta: "", min: nil, task: $0, habit: nil)
            }
        }
    }
    private func isDone(_ p: PlanItem) -> Bool { p.task?.done ?? p.habit?.done ?? false }
    private var left: Int { kind == .tasks ? board.openTotal : items.filter { !isDone($0) }.count }

    private var summary: String {
        switch kind {
        case .habits: return "Habits \(items.count - left)/\(items.count)"
        case .calendar: return left == 0 ? "No events today" : "\(left) event\(left == 1 ? "" : "s") today"
        case .matrix: return (1...4).map { "Q\($0) \(board.open($0))" }.joined(separator: " · ")
        case .progress: return "\(board.streak(entry.date))-day streak"
        case .today: return items.first { !isDone($0) }?.title ?? "Nothing planned"
        default: return "\(left) task\(left == 1 ? "" : "s")"
        }
    }

    private func stack(_ symbol: String, _ text: String) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                Text(text).font(.system(size: 18, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1)
            }
        }
    }

    @ViewBuilder private var circle: some View {
        switch kind {
        case .today, .habits:
            Gauge(value: Double(items.count - left), in: 0...Double(max(1, items.count))) {
                Image(systemName: kind == .habits ? "heart.fill" : "checklist")
            } currentValueLabel: {
                Text("\(items.count - left)/\(items.count)")
            }
            .gaugeStyle(.accessoryCircular)
        case .calendar: stack("calendar", "\(left)")
        case .progress: stack("flame.fill", "\(board.streak(entry.date))")
        case .add:
            if #available(iOS 17.0, *) {
                Button(intent: OpenActionIntent(action: "add:0")) {
                    ZStack {
                        AccessoryWidgetBackground()
                        Image(systemName: "plus").font(.system(size: 24, weight: .bold))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add task")
            } else {
                stack("plus", "Task")
            }
        default: stack("checkmark.square", "\(left)")
        }
    }

    private func count(_ q: Int) -> some View {
        HStack(spacing: 4) {
            Text(board.name(q)).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Text("\(board.open(q))").font(.system(size: 16, weight: .bold))
        }
        .frame(maxWidth: .infinity)
    }

    /// The week containing the entry's day, for the dot strips.
    private var weekDays: [Date] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: entry.date)?.start ?? entry.date
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    /// Seven days, a dot each (filled when `marks` says so), today bold.
    private func strip(_ marks: [Bool]) -> some View {
        HStack(spacing: 0) {
            ForEach(weekDays.indices, id: \.self) { i in
                let today = Calendar.current.isDate(weekDays[i], inSameDayAs: entry.date)
                VStack(spacing: 2) {
                    Text(weekDays[i].formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 9, weight: today ? .bold : .regular))
                    Image(systemName: marks.indices.contains(i) && marks[i] ? "circle.fill" : "circle")
                        .font(.system(size: 8))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func quad(_ q: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            count(q)
            Text(board.tasks(in: q).first { !$0.done }?.title ?? "–")
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func addButton(_ q: Int) -> some View {
        let face = Text("+ \(board.name(q))")
            .font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity).padding(.vertical, 6)
            .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
        if #available(iOS 17.0, *) {
            Button(intent: OpenActionIntent(action: "addq:\(q)")) { face }.buttonStyle(.plain)
        } else {
            face
        }
    }

    @ViewBuilder private var rectangle: some View {
        switch kind {
        case .matrix:
            VStack(spacing: 6) {
                HStack(spacing: 8) { quad(1); quad(2) }
                HStack(spacing: 8) { quad(3); quad(4) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        case .add:
            VStack(spacing: 5) {
                HStack(spacing: 5) { addButton(1); addButton(2) }
                HStack(spacing: 5) { addButton(3); addButton(4) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .progress:
            VStack(alignment: .leading, spacing: 4) {
                Text("\(board.streak(entry.date))-day streak").font(.system(size: 15, weight: .semibold))
                strip(weekDays.map { board.days[Board.key($0), default: 0] > 0 })
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .calendar:
            VStack(alignment: .leading, spacing: 4) {
                strip(weekDays.map { !board.items(on: $0).isEmpty })
                if items.isEmpty {
                    Text("No events today").font(.system(size: 14, weight: .medium))
                } else {
                    ForEach(items.prefix(2)) { LockRow(item: $0) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        default:
            VStack(alignment: .leading, spacing: 4) {
                if items.isEmpty {
                    Text("Nothing planned").font(.system(size: 15, weight: .medium))
                } else {
                    ForEach(items.prefix(3)) { LockRow(item: $0) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    var body: some View {
        switch family {
        case .accessoryInline: Text(summary)
        case .accessoryCircular: circle
        default: rectangle
        }
    }
}
#endif
