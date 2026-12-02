import AppIntents
import SwiftUI
import WidgetKit

// "Do This Task Now" widgets: Home Screen, Today view and Lock Screen.
// Data comes from lib/services/dtn_widget_bridge.dart via the App Group.
// Buttons need iOS 17; on iOS 16 the same widgets show without them and a tap
// opens the app.

private let accent = Color(red: 0.04, green: 0.52, blue: 1.0)

private func quadColor(_ q: Int) -> Color {
    switch q {
    case 1: return Color(red: 0.95, green: 0.31, blue: 0.13)
    case 2: return Color(red: 0.50, green: 0.73, blue: 0.0)
    case 3: return Color(red: 0.0, green: 0.64, blue: 0.94)
    default: return Color(red: 1.0, green: 0.73, blue: 0.0)
    }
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
    let icon: String
    let action: String
    var body: some View {
        if #available(iOS 17.0, *) {
            Button(intent: OpenActionIntent(action: action)) {
                Label(label, systemImage: icon).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            .tint(accent)
        }
    }
}

private struct HomeView: View {
    let entry: DtnEntry
    let rows: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("DO THIS TASK NOW").font(.system(size: 10, weight: .bold)).foregroundColor(accent)
                Spacer(minLength: 2)
                Text("\(entry.count)").font(.system(size: 12, weight: .bold)).foregroundColor(.secondary)
            }
            if entry.tasks.isEmpty {
                Text("Nothing queued").font(.system(size: 15, weight: .semibold))
            }
            ForEach(entry.tasks.prefix(rows)) { task in
                HStack(spacing: 8) {
                    DoneButton(task: task)
                    Text(task.title)
                        .font(.system(size: rows == 1 ? 15 : 14, weight: .semibold))
                        .lineLimit(rows == 1 ? 2 : 1)
                    Spacer(minLength: 0)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if let first = entry.tasks.first {
                    ActionButton(label: "Start", icon: "play.fill", action: "start:\(first.id)")
                }
                if rows > 1 || entry.tasks.isEmpty {
                    ActionButton(label: "Add", icon: "plus", action: "add:0")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct DtnWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DtnEntry

    private var isAccessory: Bool {
        family == .accessoryInline || family == .accessoryCircular || family == .accessoryRectangular
    }

    @ViewBuilder private var content: some View {
        switch family {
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
            HStack(spacing: 8) {
                if let first = entry.tasks.first { DoneButton(task: first) }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Do This Task Now").font(.system(size: 11, weight: .bold))
                    Text(entry.tasks.first?.title ?? "Nothing queued")
                        .font(.system(size: 14, weight: .semibold)).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
        case .systemSmall: HomeView(entry: entry, rows: 1)
        case .systemMedium: HomeView(entry: entry, rows: 2)
        default: HomeView(entry: entry, rows: 6)
        }
    }

    var body: some View {
        if #available(iOS 17.0, *) {
            content.containerBackground(for: .widget) {
                if isAccessory { Color.clear } else { Color(.systemBackground) }
            }
        } else if isAccessory {
            content
        } else {
            content.padding(16).background(Color(.systemBackground))
        }
    }
}

@main
struct DtnWidget: Widget {
    let kind = "DtnWidget" // == iOSName in DtnWidgetBridge

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DtnProvider()) { DtnWidgetEntryView(entry: $0) }
            .configurationDisplayName("Do This Task Now")
            .description("Your top tasks. Complete, start or add right from the widget.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                                .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
