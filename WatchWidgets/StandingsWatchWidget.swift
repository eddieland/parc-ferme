import ParcFermeKit
import SwiftUI
import WidgetKit

// One complication for each table, because the watch has no settings: the favourite comes from the iPhone's widget.

struct DriversWatchWidget: Widget {
    var body: some WidgetConfiguration {
        // As in `NextSessionWatchWidget`, the kind must never change.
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

    private var entry: StandingsWatchEntry {
        let choices = PhoneChoicesStore.shared.choices
        return StandingsWatchEntry(
            outlook: SeasonStore.shared.standings(
                championship, at: .now, favourite: choices.favourites[championship]),
            theme: choices.theme)
    }

    func placeholder(in _: Context) -> StandingsWatchEntry { entry }

    /// The gallery can ask before anything was fetched. There are no standings in the app to show then, so it waits for
    /// the real ones, but not long: a slow answer is there the next time.
    func getSnapshot(in context: Context, completion: @escaping @Sendable (StandingsWatchEntry) -> Void) {
        let mustFetch = context.isPreview && entry.outlook.label == nil
        Task {
            if mustFetch {
                Task { await SeasonUpdater.widgets.refresh(.standings) }
                for _ in 0..<30 where entry.outlook.label == nil { try? await Task.sleep(for: .milliseconds(100)) }
            }
            completion(entry)
        }
    }

    /// One entry: the standings change only with new data. The calendar comes first, because it says when that is.
    func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<StandingsWatchEntry>) -> Void) {
        Task {
            await SeasonUpdater.widgets.refresh()
            await SeasonUpdater.widgets.refresh(.standings)
            completion(
                Timeline(entries: [entry], policy: .after(SeasonStore.shared.nextStandingsFetch(after: .now))))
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
