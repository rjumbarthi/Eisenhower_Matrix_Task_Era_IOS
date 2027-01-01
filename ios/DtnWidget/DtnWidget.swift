import AppIntents
import SwiftUI
import WidgetKit

// "Do This Task Now" widgets: Home Screen, Today view and Lock Screen.
// Data comes from lib/services/dtn_widget_bridge.dart via the App Group.
// Buttons need iOS 17; on iOS 16 the same widgets show without them and a tap
// opens the app.

func quadColor(_ q: Int) -> Color {
    switch q {
    case 1: return Color(red: 0.95, green: 0.31, blue: 0.13)
    case 2: return Color(red: 0.50, green: 0.73, blue: 0.0)
    case 3: return Color(red: 0.0, green: 0.64, blue: 0.94)
    default: return Color(red: 1.0, green: 0.73, blue: 0.0)
    }
}

enum LockSize { case inline, circular, rectangular }

/// Widget sizes; the Lock Screen ones exist on iPhone and iPad only.
func sizes(_ home: [WidgetFamily], lock: [LockSize] = []) -> [WidgetFamily] {
    #if os(iOS)
    return home + lock.map { l -> WidgetFamily in
        switch l {
        case .inline: return .accessoryInline
        case .circular: return .accessoryCircular
        case .rectangular: return .accessoryRectangular
        }
    }
    #else
    return home
    #endif
}

struct DtnEntry: TimelineEntry {
    let date: Date
    let tasks: [WidgetTask]
    let count: Int

    static let sample = DtnEntry(date: Date(), tasks: [
        WidgetTask(id: 1, title: "Finish the proposal", q: 1),
        WidgetTask(id: 2, title: "Plan next week", q: 2),
        WidgetTask(id: 3, title: "Reply to Sam", q: 3),
    ], count: 3)
}

struct DtnProvider: TimelineProvider {
    private func read() -> DtnEntry {
        DtnEntry(date: Date(), tasks: WidgetStore.tasks, count: WidgetStore.count)
    }
    func placeholder(in context: Context) -> DtnEntry { .sample }
    func getSnapshot(in context: Context, completion: @escaping (DtnEntry) -> Void) {
        completion(context.isPreview ? .sample : read())
    }
    // Flutter reloads the widget on every change, so no refresh policy.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DtnEntry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .never))
    }
}

private struct DoneButton: View {
    let task: WidgetTask
    var body: some View {
        if #available(iOS 17.0, *) {
            Button(intent: CompleteTaskIntent(taskId: task.id)) {
                Image(systemName: "circle").font(.system(size: 20)).foregroundColor(quadColor(task.q))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Complete \(task.title)")
        } else {
            Circle().fill(quadColor(task.q)).frame(width: 8, height: 8)
        }
    }
}

private struct ActionButton: View {
    let label: String
    let action: String
    let color: Color
    var body: some View {
        if #available(iOS 17.0, *) {
            Button(intent: OpenActionIntent(action: action)) {
                Text(label).tx(12, .semibold).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .card(color, radius: 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// The Focus tab's card: the one task, outlined in its quadrant's colour.
private struct HomeView: View {
    let entry: DtnEntry
    let more: Int // extra tasks listed under the card

    var body: some View {
        let first = entry.tasks.first
        let color = quadColor(first?.q ?? 3)
        VStack(spacing: 8) {
            VStack(spacing: 4) {
                Text("DO THIS TASK NOW").tx(12, .bold).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text(first?.title ?? "Nothing queued").tx(16, .semibold)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                if let first {
                    Text("Q\(first.q) · \(WidgetStore.board.name(first.q))").tx(10).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    if let first {
                        TaskTick(id: first.id, title: first.title, color: color, done: false, size: 28)
                        ActionButton(label: "Start now", action: "start:\(first.id)", color: color)
                    } else {
                        ActionButton(label: "+ Add task", action: "add:0", color: color)
                    }
                }
            }
            .padding(9)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .card(color, radius: 14)
            if more > 0 {
                TaskRail(tasks: entry.tasks.dropFirst().prefix(more).map {
                    BoardTask(id: $0.id, title: $0.title, q: $0.q, done: false, due: nil)
                }, detail: true)
            }
        }
    }
}

struct DtnWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DtnEntry

    private var isAccessory: Bool {
        #if os(iOS)
        return family == .accessoryInline || family == .accessoryCircular || family == .accessoryRectangular
        #else
        return false
        #endif
    }

    @ViewBuilder private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryInline:
            Text(entry.tasks.first?.title ?? "Nothing queued")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "checkmark.square").font(.system(size: 14))
                    Text("\(entry.count)").font(.system(size: 18, weight: .bold))
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                Text("DO THIS NOW").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                ForEach(entry.tasks.prefix(2)) { t in
                    HStack(spacing: 6) {
                        DoneButton(task: t)
                        Text(t.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
                if entry.tasks.isEmpty {
                    Text("Nothing queued").font(.system(size: 15)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #endif
        case .systemLarge: HomeView(entry: entry, more: 5)
        default: HomeView(entry: entry, more: 0)
        }
    }

    var body: some View {
        if !isAccessory {
            content.chrome(WidgetStore.board.look)
        } else if #available(iOS 17.0, *) {
            content.containerBackground(for: .widget) { Color.clear }
        } else {
            content
        }
    }
}

struct DtnWidget: Widget {
    let kind = "DtnWidget" // == iOSName in DtnWidgetBridge

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DtnProvider()) { DtnWidgetEntryView(entry: $0) }
            .configurationDisplayName("Do This Task Now")
            .description("Your top tasks. Complete, start or add right from the widget.")
            .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], lock: [.inline, .circular, .rectangular]))
            .contentMarginsDisabled()
    }
}
