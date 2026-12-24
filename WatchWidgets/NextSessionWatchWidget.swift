import ParcFermeKit
import SwiftUI
import WidgetKit

struct NextSessionWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: SessionOutlook.widgetKind,
            // As many as on the iPhone. The midnights before a race weekend are among them.
            provider: OutlookProvider(limit: 30) { SeasonStore.shared.dailyUpNexts(from: $0, in: $1, limit: $2) }
        ) { entry in
            NextSessionWatchView(entry: entry)
        }
        .configurationDisplayName("Next Session")
        .description("Count down to the next session.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct NextSessionWatchView: View {
    let entry: OutlookEntry<UpNext>

    @Environment(\.widgetFamily) private var family
    @Colors private var colors: ComplicationColors?

    init(entry: OutlookEntry<UpNext>) {
        self.entry = entry
        _colors = Colors(theme: entry.theme)
    }

    var body: some View {
        UpNextComplication(upNext: entry.outlook, shape: shape, colors: colors)
            // Only the Smart Stack shows it.
            .containerBackground(entry.theme.field, for: .widget)
            .widgetURL(entry.outlook.session.session?.race.link)
    }

    private var shape: ComplicationShape {
        switch family {
        case .accessoryCircular: .circular
        case .accessoryCorner: .corner
        case .accessoryInline: .inline
        default: .rectangular
        }
    }
}

#Preview(as: .accessoryRectangular) {
    NextSessionWatchWidget()
} timeline: {
    OutlookEntry(outlook: SeasonStore.shared.upNext(at: .now), theme: .lime)
}
