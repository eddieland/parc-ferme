import ParcFermeKit
import SwiftUI
import WidgetKit

/// A placeholder that shows fixed text until there is a calendar to read.
struct NextSessionWidget: Widget {
    var body: some WidgetConfiguration {
        // Widgets already on a Home Screen are matched by `kind`, so it must never change.
        StaticConfiguration(kind: "NextSession", provider: NextSessionProvider()) { entry in
            NextSessionView(theme: entry.theme)
        }
        .configurationDisplayName("Next Session")
        .description("The next session of the season.")
        .supportedFamilies([.systemSmall])
    }
}

struct NextSessionEntry: TimelineEntry {
    let date: Date
    let theme: Theme
}

struct NextSessionProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextSessionEntry {
        NextSessionEntry(date: .now, theme: ThemeStore.shared.theme)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextSessionEntry) -> Void) {
        completion(NextSessionEntry(date: .now, theme: ThemeStore.shared.theme))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextSessionEntry>) -> Void) {
        completion(Timeline(entries: [NextSessionEntry(date: .now, theme: ThemeStore.shared.theme)], policy: .never))
    }
}

struct NextSessionView: View {
    let theme: Theme

    // Tinted and clear Home Screens and StandBy remove the background.
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        NextSessionCard(theme: theme, hasBackground: hasBackground)
            .containerBackground(for: .widget) { ThemeBackground(theme: theme) }
    }
}

#Preview(as: .systemSmall) {
    NextSessionWidget()
} timeline: {
    for theme in Theme.all {
        NextSessionEntry(date: .now, theme: theme)
    }
}
