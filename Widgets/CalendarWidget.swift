import ParcFermeKit
import SwiftUI
import WidgetKit

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        // Widgets already on a Home Screen are matched by `kind`, so it must never change.
        StaticConfiguration(
            kind: "SeasonCalendar", provider: OutlookProvider(outlooks: SeasonStore.shared.seasonOutlooks)
        ) { entry in
            CalendarView(entry: entry)
        }
        .configurationDisplayName("Season Calendar")
        .description("See the coming races, their dates and which weekends have a Sprint.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct CalendarView: View {
    let entry: OutlookEntry<SeasonOutlook>

    @Environment(\.widgetFamily) private var family
    // As in the next-session widget.
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        CalendarCard(
            outlook: entry.outlook, theme: entry.theme, size: family == .systemLarge ? .large : .medium,
            hasBackground: hasBackground
        )
        .containerBackground(for: .widget) {
            if entry.outlook.race == nil {
                ThemeBackground(theme: entry.theme)
            } else {
                // Text covers the whole widget, so no pattern.
                entry.theme.field
            }
        }
        .widgetURL(entry.outlook.race?.link)
    }
}

#Preview(as: .systemLarge) {
    CalendarWidget()
} timeline: {
    for theme in Theme.all {
        OutlookEntry(outlook: SeasonStore.shared.seasonOutlook(at: .now), theme: theme)
    }
}
