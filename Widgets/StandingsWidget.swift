import ParcFermeKit
import SwiftUI
import WidgetKit

struct StandingsWidget: Widget {
    var body: some WidgetConfiguration {
        // Widgets already on a Home Screen are matched by `kind`, so it must never change.
        AppIntentConfiguration(kind: "Standings", provider: StandingsProvider()) { entry in
            StandingsView(entry: entry)
        }
        .configurationDisplayName("Standings")
        .description("See the drivers' or constructors' standings, always with your favourite.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct StandingsEntry: TimelineEntry {
    let outlook: StandingsOutlook
    let theme: Theme

    var date: Date { outlook.now }
}

struct StandingsProvider: AppIntentTimelineProvider {
    private func entry(_ intent: StandingsIntent, isPreview: Bool = false) -> StandingsEntry {
        StandingsEntry(
            outlook: SeasonStore.shared.standings(
                intent.table.championship, at: .now, favourite: intent.favourite, isPreview: isPreview),
            theme: ThemeStore.shared.theme)
    }

    func placeholder(in context: Context) -> StandingsEntry {
        entry(StandingsIntent(), isPreview: context.isPreview)
    }

    func snapshot(for intent: StandingsIntent, in context: Context) -> StandingsEntry {
        entry(intent, isPreview: context.isPreview)
    }

    /// One entry: the standings change only with new data. The calendar comes first, because it says when that is.
    func timeline(for intent: StandingsIntent, in _: Context) async -> Timeline<StandingsEntry> {
        await SeasonUpdater.refreshCalendar()
        await SeasonUpdater.widgets.refresh(.standings)
        return Timeline(
            entries: [entry(intent)], policy: .after(SeasonStore.shared.nextStandingsFetch(after: .now)))
    }
}

struct StandingsView: View {
    let entry: StandingsEntry

    @Environment(\.widgetFamily) private var family
    @HasBackground private var hasBackground

    var body: some View {
        content
            // Text covers the whole widget, so no pattern.
            .containerBackground(for: .widget) { entry.theme.field }
            .widgetURL(entry.outlook.championship.link)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryRectangular:
            StandingsRectangular(outlook: entry.outlook)
        default:
            StandingsCard(outlook: entry.outlook, theme: entry.theme, size: size, hasBackground: hasBackground)
        }
    }

    private var size: StandingsCard.Size {
        switch family {
        case .systemLarge: .large
        case .systemMedium: .medium
        default: .small
        }
    }
}

#Preview(as: .systemLarge) {
    StandingsWidget()
} timeline: {
    for theme in Theme.all {
        StandingsEntry(outlook: SeasonStore.shared.standings(.drivers, at: .now), theme: theme)
    }
}
