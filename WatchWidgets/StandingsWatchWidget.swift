import ParcFermeKit
import SwiftUI
import WidgetKit

// One complication for each table, because the watch has no settings: the favourite comes from the iPhone's widget.

struct DriversWatchWidget: Widget {
    var body: some WidgetConfiguration {
        // Complications already on a face are matched by `kind`, so it must never change.
        StaticConfiguration(
            kind: "DriverStandings", provider: StandingsWatchProvider(championship: .drivers)
        ) { entry in
            StandingsWatchView(entry: entry)
        }
        .configurationDisplayName("Drivers")
        .description("See who leads the drivers' standings, and your favourite.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct ConstructorsWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "ConstructorStandings", provider: StandingsWatchProvider(championship: .constructors)
        ) { entry in
            StandingsWatchView(entry: entry)
        }
        .configurationDisplayName("Constructors")
        .description("See who leads the constructors' standings, and your favourite.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct StandingsWatchEntry: TimelineEntry {
    let outlook: StandingsOutlook
    let theme: Theme

    var date: Date { outlook.now }
}

struct StandingsWatchProvider: TimelineProvider {
    let championship: Championship

    private func entry(isPreview: Bool = false) -> StandingsWatchEntry {
        let choices = PhoneChoicesStore.shared.choices
        return StandingsWatchEntry(
            outlook: SeasonStore.shared.standings(
                championship, at: .now, favourite: choices.favourites[championship], isPreview: isPreview),
            theme: choices.theme)
    }

    func placeholder(in context: Context) -> StandingsWatchEntry { entry(isPreview: context.isPreview) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (StandingsWatchEntry) -> Void) {
        completion(entry(isPreview: context.isPreview))
    }

    /// One entry: the standings change only with new data. The calendar comes first, because it says when that is.
    func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<StandingsWatchEntry>) -> Void) {
        Task {
            await SeasonUpdater.refreshCalendar()
            await SeasonUpdater.widgets.refresh(.standings)
            completion(
                Timeline(entries: [entry()], policy: .after(SeasonStore.shared.nextStandingsFetch(after: .now))))
        }
    }
}

private struct StandingsWatchView: View {
    let entry: StandingsWatchEntry

    @Colors private var colors: ComplicationColors?

    init(entry: StandingsWatchEntry) {
        self.entry = entry
        _colors = Colors(theme: entry.theme)
    }

    var body: some View {
        StandingsComplication(outlook: entry.outlook, colors: colors)
            .containerBackground(entry.theme.field, for: .widget)
            .widgetURL(entry.outlook.championship.link)
    }
}
