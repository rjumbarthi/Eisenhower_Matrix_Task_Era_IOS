import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// Matrix, calendar and history widgets + the Lock Screen Live Activity.
// Data: WidgetStore.board, written by lib/services/matrix_widget_bridge.dart.
// Buttons need iOS 17; on iOS 16 a tap opens the app.

@main
struct TaskEraWidgets: WidgetBundle {
    var body: some Widget {
        DtnWidget()
        MatrixWidget()
        TaskListWidget()
        QuickAddWidget()
        TodayWidget()
        WeekWidget()
        MonthWidget()
        YearWidget()
        MatrixLiveActivity()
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

/// The 2×2 glyph with one quadrant filled.
struct QuadGlyph: View {
    let q: Int
    var size: CGFloat = 14
    var tint: Color?

    private func cell(_ n: Int) -> some View {
        let c = tint ?? quadColor(q)
        return RoundedRectangle(cornerRadius: size * 0.12)
            .fill(n == q ? c : Color.clear)
            .overlay(RoundedRectangle(cornerRadius: size * 0.12)
                .stroke(n == q ? c : Color.secondary.opacity(0.4), lineWidth: 1))
            .frame(width: size * 0.45, height: size * 0.45)
    }
    var body: some View {
        VStack(spacing: size * 0.1) {
            HStack(spacing: size * 0.1) { cell(1); cell(2) }
            HStack(spacing: size * 0.1) { cell(3); cell(4) }
        }
        .accessibilityHidden(true)
    }
}

struct CheckBox: View {
    let task: BoardTask
    var size: CGFloat = 15
    var live = false

    private var mark: some View {
        Image(systemName: task.done ? "checkmark.square.fill" : "square")
            .font(.system(size: size)).foregroundColor(quadColor(task.q))
    }
    var body: some View {
        if #available(iOS 17.0, *) {
            if live {
                Button(intent: LiveToggleIntent(taskId: task.id, done: !task.done)) { mark }
                    .buttonStyle(.plain).accessibilityLabel(label)
            } else {
                Button(intent: ToggleTaskIntent(taskId: task.id, done: !task.done)) { mark }
                    .buttonStyle(.plain).accessibilityLabel(label)
            }
        } else {
            mark
        }
    }
    private var label: String { (task.done ? "Reopen " : "Complete ") + task.title }
}

struct TaskRow: View {
    let task: BoardTask
    var glyph = false
    var font: CGFloat = 12
    var live = false

    var body: some View {
        HStack(spacing: 6) {
            CheckBox(task: task, size: font + 3, live: live)
            Text(task.title)
                .font(.system(size: font, weight: .medium))
                .strikethrough(task.done)
                .foregroundColor(task.done ? .secondary : .primary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if glyph { QuadGlyph(q: task.q) }
        }
    }
}

struct MoreLabel: View {
    let hidden: Int
    var body: some View {
        if hidden > 0 {
            Text("+\(hidden)").font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
        }
    }
}

extension View {
    @ViewBuilder func widgetBackground() -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { Color(.systemBackground) }
        } else {
            padding(14).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(.systemBackground))
        }
    }
}

// MARK: - Matrix

struct QuadList: View {
    let board: Board
    let q: Int
    let rows: Int
    var font: CGFloat = 12
    var live = false

    var body: some View {
        let all = board.tasks(in: q)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                QuadGlyph(q: q)
                Text(board.name(q)).font(.system(size: 11, weight: .bold))
                    .foregroundColor(quadColor(q)).lineLimit(1)
                Text("\(board.open(q))").font(.system(size: 11)).foregroundColor(.secondary)
            }
            ForEach(all.prefix(rows)) { TaskRow(task: $0, font: font, live: live) }
            MoreLabel(hidden: all.count - rows)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct MatrixView: View {
    @Environment(\.widgetFamily) private var family
    let board: Board

    var body: some View {
        let rows = family == .systemMedium ? 1 : 4
        VStack(spacing: 6) {
            HStack(spacing: 10) { QuadList(board: board, q: 1, rows: rows); QuadList(board: board, q: 2, rows: rows) }
            Divider()
            HStack(spacing: 10) { QuadList(board: board, q: 3, rows: rows); QuadList(board: board, q: 4, rows: rows) }
        }
    }
}

struct MatrixWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MatrixWidget", provider: BoardProvider()) {
            MatrixView(board: $0.board).widgetBackground()
        }
        .configurationDisplayName("Matrix")
        .description("All four quadrants. Tick tasks off right here.")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

// MARK: - Task list

struct TaskListView: View {
    @Environment(\.widgetFamily) private var family
    let board: Board

    var body: some View {
        let open = board.tasks.filter { !$0.done && $0.q > 0 }
        let rows = family == .systemSmall ? 4 : 3
        VStack(alignment: .leading, spacing: 6) {
            if family != .systemSmall {
                HStack(spacing: 14) {
                    ForEach(1...4, id: \.self) { q in
                        HStack(spacing: 5) {
                            QuadGlyph(q: q, size: 18)
                            Text("\(board.open(q))").font(.system(size: 13, weight: .bold))
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            if open.isEmpty { Text("Nothing queued").font(.system(size: 13)).foregroundColor(.secondary) }
            ForEach(open.prefix(rows)) { TaskRow(task: $0, glyph: true) }
            MoreLabel(hidden: board.openTotal - min(rows, open.count))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct TaskListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TaskListWidget", provider: BoardProvider()) {
            TaskListView(board: $0.board).widgetBackground()
        }
        .configurationDisplayName("Task List")
        .description("Your next tasks and how many wait in each quadrant.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Quick add

struct QuickAddView: View {
    let board: Board

    @ViewBuilder private func tile(_ q: Int) -> some View {
        let face = QuadGlyph(q: q, size: 30).frame(maxWidth: .infinity, maxHeight: .infinity)
        if #available(iOS 17.0, *) {
            Button(intent: OpenActionIntent(action: "addq:\(q)")) { face.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to \(board.name(q))")
        } else {
            face
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) { tile(1); Divider(); tile(2) }
            Divider()
            HStack(spacing: 0) { tile(3); Divider(); tile(4) }
        }
    }
}

struct QuickAddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickAddWidget", provider: BoardProvider()) {
            QuickAddView(board: $0.board).widgetBackground()
        }
        .configurationDisplayName("Quick Add")
        .description("Tap a quadrant to add a task to it.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Calendar

private let cal = Calendar.current

private func weekdayNames() -> [String] {
    let s = cal.shortStandaloneWeekdaySymbols, first = cal.firstWeekday - 1
    return Array(s[first...] + s[..<first])
}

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

private func monthTitle(_ d: Date) -> String {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("MMMyyyy")
    return f.string(from: d)
}

struct DayNumber: View {
    let day: Date
    let today: Date
    var size: CGFloat = 11

    var body: some View {
        let isToday = cal.isDate(day, inSameDayAs: today)
        Text("\(cal.component(.day, from: day))")
            .font(.system(size: size, weight: isToday ? .bold : .regular))
            .foregroundColor(isToday ? Color(.systemBackground) : .primary)
            .frame(width: size * 1.65, height: size * 1.65)
            .background(Circle().fill(isToday ? Color.primary : Color.clear))
    }
}

struct WeekdayHeader: View {
    var size: CGFloat = 9
    var body: some View {
        let names = weekdayNames()
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                Text(names[i]).font(.system(size: size)).foregroundColor(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
            }
        }
    }
}

/// Day number with coloured task/event chips under it.
struct DayColumn: View {
    let board: Board
    let day: Date?
    let today: Date
    let chips: Int

    var body: some View {
        VStack(spacing: 1) {
            if let day {
                let items = board.items(on: day)
                DayNumber(day: day, today: today, size: 10)
                ForEach(items.prefix(chips)) { item in
                    Text(item.title)
                        .font(.system(size: 7.5, weight: .medium)).lineLimit(1)
                        .strikethrough(item.done)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 2).padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 2).fill(quadColor(item.q).opacity(0.25)))
                }
                if items.count > chips {
                    Text("+\(items.count - chips)").font(.system(size: 7)).foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 0.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct CalendarHeader: View {
    let title: String
    let scope: String

    @ViewBuilder private func arrow(_ step: Int) -> some View {
        if #available(iOS 17.0, *) {
            Button(intent: ShiftCalendarIntent(scope: scope, step: step)) {
                Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(.secondary)
                    .frame(width: 26, height: 20).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step < 0 ? "Previous" : "Next")
        }
    }
    var body: some View {
        HStack(spacing: 2) {
            arrow(-1)
            Text(title).font(.system(size: 14, weight: .bold))
            arrow(1)
            Spacer(minLength: 0)
        }
    }
}

struct WeekView: View {
    let entry: BoardEntry
    var body: some View {
        let start = cal.date(byAdding: .day, value: entry.weekOffset * 7, to: weekStart(entry.date)) ?? entry.date
        VStack(spacing: 4) {
            CalendarHeader(title: monthTitle(start), scope: "week")
            WeekdayHeader()
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    DayColumn(board: entry.board, day: cal.date(byAdding: .day, value: i, to: start),
                              today: entry.date, chips: 4)
                }
            }
        }
    }
}

struct MonthView: View {
    let entry: BoardEntry
    var body: some View {
        let thisMonth = cal.dateInterval(of: .month, for: entry.date)?.start ?? entry.date
        let month = cal.date(byAdding: .month, value: entry.monthOffset, to: thisMonth) ?? entry.date
        let weeks = monthWeeks(month)
        VStack(spacing: 3) {
            CalendarHeader(title: monthTitle(month), scope: "month")
            WeekdayHeader()
            ForEach(weeks.indices, id: \.self) { w in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<7, id: \.self) { d in
                        DayColumn(board: entry.board, day: weeks[w][d], today: entry.date,
                                  chips: weeks.count > 5 ? 1 : 2)
                    }
                }
            }
        }
    }
}

struct TodayView: View {
    let entry: BoardEntry
    var body: some View {
        let items = entry.board.items(on: entry.date)
        let weeks = monthWeeks(entry.date)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(cal.component(.day, from: entry.date))").font(.system(size: 30, weight: .semibold))
                    Text(entry.date, format: .dateTime.weekday(.wide)).font(.system(size: 13, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                if items.isEmpty { Text("Nothing due").font(.system(size: 12)).foregroundColor(.secondary) }
                ForEach(items.prefix(3)) { item in
                    if item.q > 0 {
                        TaskRow(task: item, glyph: true, font: 11)
                    } else {
                        Text(item.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    }
                }
                MoreLabel(hidden: items.count - 3)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.date, format: .dateTime.month(.wide)).font(.system(size: 13, weight: .bold))
                WeekdayHeader(size: 8)
                ForEach(weeks.indices, id: \.self) { w in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { d in
                            Group {
                                if let day = weeks[w][d] {
                                    DayNumber(day: day, today: entry.date, size: weeks.count > 5 ? 8 : 9)
                                } else {
                                    Color.clear.frame(height: 1)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayWidget", provider: BoardProvider()) { TodayView(entry: $0).widgetBackground() }
            .configurationDisplayName("Today")
            .description("What's due today next to this month.")
            .supportedFamilies([.systemMedium])
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekWidget", provider: BoardProvider()) { WeekView(entry: $0).widgetBackground() }
            .configurationDisplayName("Week")
            .description("Your week, day by day.")
            .supportedFamilies([.systemMedium])
    }
}

struct MonthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MonthWidget", provider: BoardProvider()) { MonthView(entry: $0).widgetBackground() }
            .configurationDisplayName("Month")
            .description("Tasks and events across the month.")
            .supportedFamilies([.systemLarge])
    }
}

// MARK: - Year

struct YearView: View {
    let entry: BoardEntry

    var body: some View {
        let year = cal.component(.year, from: entry.date)
        let board = entry.board
        let total = board.days.filter { $0.key.hasPrefix("\(year)-") }.reduce(0) { $0 + $1.value }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(String(year)).font(.system(size: 15, weight: .bold))
                Spacer()
                Text("\(total)").font(.system(size: 13, weight: .bold))
                Text("tasks completed").font(.system(size: 13)).foregroundColor(.secondary)
            }
            Canvas { ctx, size in
                guard let interval = cal.dateInterval(of: .year, for: entry.date) else { return }
                let days = cal.dateComponents([.day], from: interval.start, to: interval.end).day ?? 365
                let rows = 11, cols = (days + rows - 1) / rows
                let labels: CGFloat = 10
                let step = min(size.width / CGFloat(cols), (size.height - labels) / CGFloat(rows))
                let missed = Set(board.missed)
                for i in 0..<days {
                    guard let day = cal.date(byAdding: .day, value: i, to: interval.start) else { continue }
                    let key = Board.key(day), n = board.days[key] ?? 0
                    let color: Color = n > 0 ? Color.green.opacity(min(1, 0.35 + 0.2 * Double(n)))
                        : missed.contains(key) ? Color.red.opacity(0.35) : Color.secondary.opacity(0.15)
                    let rect = CGRect(x: CGFloat(i / rows) * step, y: CGFloat(i % rows) * step,
                                      width: step - 1, height: step - 1)
                    let path = Path(roundedRect: rect, cornerRadius: 1.5)
                    ctx.fill(path, with: .color(color))
                    if cal.isDate(day, inSameDayAs: entry.date) {
                        ctx.stroke(path, with: .color(.primary), lineWidth: 1)
                    }
                    if cal.component(.day, from: day) == 1 {
                        let m = cal.shortMonthSymbols[cal.component(.month, from: day) - 1]
                        ctx.draw(Text(m).font(.system(size: 7)).foregroundColor(.secondary),
                                 at: CGPoint(x: CGFloat(i / rows) * step, y: CGFloat(rows) * step + 5), anchor: .leading)
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}

struct YearWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "YearWidget", provider: BoardProvider()) { YearView(entry: $0).widgetBackground() }
            .configurationDisplayName("Year")
            .description("Tasks completed each day this year.")
            .supportedFamilies([.systemMedium])
    }
}

// MARK: - Live Activity

/// Two of these (Q1+Q2, Q3+Q4) form the Live Matrix: one is limited to 160 pt.
struct MatrixLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MatrixAttributes.self) { context in
            let first = context.attributes.firstQuad
            HStack(alignment: .top, spacing: 10) {
                QuadList(board: context.state.board, q: first, rows: 5, live: true)
                Divider()
                QuadList(board: context.state.board, q: first + 1, rows: 5, live: true)
            }
            .padding(12)
            .frame(maxHeight: 160)
        } dynamicIsland: { context in
            let first = context.attributes.firstQuad, board = context.state.board
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { QuadGlyph(q: first, size: 22) }
                DynamicIslandExpandedRegion(.trailing) { QuadGlyph(q: first + 1, size: 22) }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .top, spacing: 10) {
                        QuadList(board: board, q: first, rows: 2, live: true)
                        QuadList(board: board, q: first + 1, rows: 2, live: true)
                    }
                }
            } compactLeading: {
                QuadGlyph(q: first)
            } compactTrailing: {
                Text("\(board.open(first) + board.open(first + 1))")
            } minimal: {
                Text("\(board.open(first) + board.open(first + 1))")
            }
        }
    }
}
