import ParcFermeKit
import SwiftUI
import WidgetKit

struct WeekendWidget: Widget {
    var body: some WidgetConfiguration {
        // Widgets already on a Home Screen are matched by `kind`, so it must never change.
        StaticConfiguration(
            kind: "WeekendSchedule", provider: OutlookProvider(outlooks: SeasonStore.shared.seasonOutlooks)
        ) { entry in
            SeasonWidgetView(entry: entry) { size, hasBackground in
                WeekendCard(outlook: entry.outlook, theme: entry.theme, size: size, hasBackground: hasBackground)
            }
        }
        .configurationDisplayName("Weekend Schedule")
        .description("Every session of the race weekend, in your time.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        // As above.
        StaticConfiguration(
            kind: "SeasonCalendar", provider: OutlookProvider(outlooks: SeasonStore.shared.seasonOutlooks)
        ) { entry in
            SeasonWidgetView(entry: entry) { size, hasBackground in
                CalendarCard(outlook: entry.outlook, theme: entry.theme, size: size, hasBackground: hasBackground)
            }
        }
        .configurationDisplayName("Season Calendar")
        .description("The coming races and their dates.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

/// What the two have in common: the background, and a tap that opens the app at the race.
private struct SeasonWidgetView<Card: View>: View {
    let entry: OutlookEntry<SeasonOutlook>
    @ViewBuilder let card: (TableSize, Bool) -> Card

    @Environment(\.widgetFamily) private var family
    // As in the next-session widget.
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        card(family == .systemLarge ? .large : .medium, hasBackground)
            .containerBackground(for: .widget) {
                // Only the card for the end of a season has no table.
                ThemeBackground(theme: entry.theme, isUnderTable: entry.outlook.race != nil)
            }
            .widgetURL(entry.outlook.race?.link)
    }
}

#Preview(as: .systemLarge) {
    WeekendWidget()
} timeline: {
    for theme in Theme.all {
        OutlookEntry(outlook: SeasonStore.shared.seasonOutlook(at: .now), theme: theme)
    }
}

#Preview(as: .systemLarge) {
    CalendarWidget()
} timeline: {
    for theme in Theme.all {
        OutlookEntry(outlook: SeasonStore.shared.seasonOutlook(at: .now), theme: theme)
    }
}
