import ParcFermeKit
import SwiftUI
import WidgetKit

struct NextSessionWidget: Widget {
    var body: some WidgetConfiguration {
        // Widgets already on a Home Screen are matched by `kind`, so it must never change.
        StaticConfiguration(kind: "NextSession", provider: NextSessionProvider()) { entry in
            NextSessionView(entry: entry)
        }
        .configurationDisplayName("Next Session")
        .description("What is on next, and how long until it starts.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

struct NextSessionEntry: TimelineEntry {
    let outlook: SessionOutlook
    let theme: Theme

    var date: Date { outlook.now }
}

struct NextSessionProvider: TimelineProvider {
    private var entry: NextSessionEntry {
        NextSessionEntry(outlook: SeasonStore.shared.outlook(at: .now), theme: ThemeStore.shared.theme)
    }

    func placeholder(in _: Context) -> NextSessionEntry { entry }

    func getSnapshot(in _: Context, completion: @escaping @Sendable (NextSessionEntry) -> Void) {
        completion(entry)
    }

    /// Fetches first if it is time to, so that the widget stays right on a phone where the app is never opened.
    func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<NextSessionEntry>) -> Void) {
        Task {
            await SeasonUpdater.widgets.refresh()
            let now = Date.now
            let theme = ThemeStore.shared.theme
            let outlooks = SeasonStore.shared.outlooks(from: now)
            // Without this the last entry could stay on screen after it stops being right.
            let end = outlooks.last?.nextChange ?? .distantFuture
            completion(
                Timeline(
                    entries: outlooks.map { NextSessionEntry(outlook: $0, theme: theme) },
                    policy: .after(min(end, SeasonStore.shared.nextFetch(after: now)))))
        }
    }
}

extension SeasonUpdater {
    /// iOS gives a widget only seconds to make a timeline, so this one waits less long for each answer than the app
    /// does. There are two only while a race that is still to come is missing from the API's list.
    fileprivate static let widgets = SeasonUpdater(
        store: .shared,
        client: JolpicaClient(userAgent: AppIdentity.current.userAgent, transport: JolpicaClient.network(timeout: 8)))
}

struct NextSessionView: View {
    let entry: NextSessionEntry

    @Environment(\.widgetFamily) private var family
    // Tinted and clear Home Screens and StandBy remove the background.
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        content
            .containerBackground(for: .widget) { ThemeBackground(theme: entry.theme) }
            .widgetURL(entry.outlook.session?.race.link)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            NextSessionCircular(outlook: entry.outlook)
        case .accessoryRectangular:
            NextSessionRectangular(outlook: entry.outlook)
        case .accessoryInline:
            NextSessionInline(outlook: entry.outlook)
        default:
            NextSessionCard(
                outlook: entry.outlook, theme: entry.theme, size: family == .systemMedium ? .medium : .small,
                hasBackground: hasBackground)
        }
    }
}

#Preview(as: .systemSmall) {
    NextSessionWidget()
} timeline: {
    for theme in Theme.all {
        NextSessionEntry(outlook: SeasonStore.shared.outlook(at: .now), theme: theme)
    }
}
