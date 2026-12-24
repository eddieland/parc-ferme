import ParcFermeKit
import SwiftUI
import WidgetKit

struct NextSessionWidget: Widget {
    var body: some WidgetConfiguration {
        // Widgets already on a Home Screen are matched by `kind`, so it must never change.
        StaticConfiguration(
            kind: "NextSession", provider: OutlookProvider(outlooks: SeasonStore.shared.outlooks)
        ) { entry in
            NextSessionView(entry: entry)
        }
        .configurationDisplayName("Next Session")
        .description("Count down to the next session. The large size adds the whole weekend.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

struct NextSessionView: View {
    let entry: OutlookEntry<SessionOutlook>

    @Environment(\.widgetFamily) private var family
    // Tinted and clear Home Screens and StandBy remove the background.
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        content
            .containerBackground(for: .widget) {
                ThemeBackground(
                    theme: entry.theme, isForWeekend: family == .systemLarge && entry.outlook.session != nil)
            }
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
                outlook: entry.outlook, theme: entry.theme, size: size, hasBackground: hasBackground)
        }
    }

    private var size: NextSessionCard.Size {
        switch family {
        case .systemLarge: .large
        case .systemMedium: .medium
        default: .small
        }
    }
}

#Preview(as: .systemSmall) {
    NextSessionWidget()
} timeline: {
    for theme in Theme.all {
        OutlookEntry(outlook: SeasonStore.shared.outlook(at: .now), theme: theme)
    }
}

#Preview(as: .systemLarge) {
    NextSessionWidget()
} timeline: {
    for theme in Theme.all {
        OutlookEntry(outlook: SeasonStore.shared.outlook(at: .now), theme: theme)
    }
}
