import ParcFermeKit
import SwiftUI
import WidgetKit

struct NextSessionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: SessionOutlook.widgetKind,
            provider: OutlookProvider(limit: 30) { SeasonStore.shared.upNexts(from: $0, in: $1, limit: $2) }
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
    let entry: OutlookEntry<UpNext>

    @Environment(\.widgetFamily) private var family
    @HasBackground private var hasBackground

    var body: some View {
        content
            .containerBackground(for: .widget) {
                ThemeBackground(
                    theme: entry.theme, isForWeekend: family == .systemLarge && session != nil,
                    hasCar: true)
            }
            .widgetURL(entry.outlook.bigRace == nil ? session?.race.link : nil)
    }

    private var session: NextSession? { entry.outlook.session.session }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            UpNextAccessory(upNext: entry.outlook, shape: .circular)
        case .accessoryRectangular:
            UpNextAccessory(upNext: entry.outlook, shape: .rectangular)
        case .accessoryInline:
            UpNextAccessory(upNext: entry.outlook, shape: .inline)
        default:
            UpNextCard(
                upNext: entry.outlook, theme: entry.theme, size: size, hasBackground: hasBackground)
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
        OutlookEntry(outlook: SeasonStore.shared.upNext(at: .now), theme: theme)
    }
}

#Preview(as: .systemLarge) {
    NextSessionWidget()
} timeline: {
    for theme in Theme.all {
        OutlookEntry(outlook: SeasonStore.shared.upNext(at: .now), theme: theme)
    }
}
