import SwiftUI
import WidgetKit

/// A placeholder that shows fixed text until there is a calendar to read.
struct NextSessionWidget: Widget {
    var body: some WidgetConfiguration {
        // Widgets already on a Home Screen are matched by `kind`, so it must never change.
        StaticConfiguration(kind: "NextSession", provider: NextSessionProvider()) { _ in
            NextSessionView()
        }
        .configurationDisplayName("Next Session")
        .description("The next session of the season.")
        .supportedFamilies([.systemSmall])
    }
}

struct NextSessionEntry: TimelineEntry {
    let date: Date
}

struct NextSessionProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextSessionEntry {
        NextSessionEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextSessionEntry) -> Void) {
        completion(NextSessionEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextSessionEntry>) -> Void) {
        completion(Timeline(entries: [NextSessionEntry(date: .now)], policy: .never))
    }
}

struct NextSessionView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "calendar")
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("Next session")
                .font(.headline)
            Text("No calendar yet")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.background, for: .widget)
    }
}

#Preview(as: .systemSmall) {
    NextSessionWidget()
} timeline: {
    NextSessionEntry(date: .now)
}
