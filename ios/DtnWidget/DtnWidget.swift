import WidgetKit
import SwiftUI

// "Do This Task Now" widget. Reads the current top task pushed from Flutter by
// lib/services/dtn_widget_bridge.dart (home_widget, shared App Group defaults).
// Tapping it opens the app (no widgetURL needed).

private let appGroupId = "group.com.port443.kaal" // == DtnWidgetBridge._appGroupId

struct DtnEntry: TimelineEntry {
    let date: Date
    let title: String
    let meta: String
}

struct DtnProvider: TimelineProvider {
    private func read() -> DtnEntry {
        let defaults = UserDefaults(suiteName: appGroupId)
        let title = defaults?.string(forKey: "dtn_title") ?? "Nothing queued"
        let meta  = defaults?.string(forKey: "dtn_meta") ?? "Do This Task Now"
        return DtnEntry(date: Date(), title: title, meta: meta)
    }

    func placeholder(in context: Context) -> DtnEntry {
        DtnEntry(date: Date(), title: "Finish the auth flow", meta: "Q2")
    }

    func getSnapshot(in context: Context, completion: @escaping (DtnEntry) -> Void) {
        completion(read())
    }

    // Flutter calls HomeWidget.updateWidget on every change, so no refresh policy.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DtnEntry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .never))
    }
}

struct DtnWidgetEntryView: View {
    var entry: DtnEntry

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 6) {
            Text(entry.meta.uppercased())
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(red: 0.50, green: 0.73, blue: 0.0))
            Text(entry.title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.primary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        // iOS 17+ supplies its own margins and requires containerBackground,
        // otherwise the widget renders a "please adopt" placeholder.
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) { Color(.systemBackground) }
        } else {
            content.padding(16)
        }
    }
}

@main
struct DtnWidget: Widget {
    let kind: String = "DtnWidget" // == iOSName in DtnWidgetBridge

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DtnProvider()) { entry in
            DtnWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Do This Task Now")
        .description("Your current top task at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
