import ParcFermeKit
import RelevanceKit
import SwiftUI
import WidgetKit

struct NextSessionWatchWidget: Widget {
    var body: some WidgetConfiguration {
        // Complications already on a face are matched by `kind`, so it must never change.
        StaticConfiguration(
            kind: "NextSession",
            // As many as on the iPhone, and one for each midnight of that week.
            provider: OutlookProvider(outlooks: SeasonStore.shared.dailyOutlooks, limit: 30)
        ) { entry in
            NextSessionWatchView(entry: entry)
        }
        .configurationDisplayName("Next Session")
        .description("Count down to the next session.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

extension OutlookProvider {
    /// Tells the Smart Stack when to move this widget up. The system asks from time to time.
    func relevance() -> WidgetRelevance<Void> {
        WidgetRelevance(
            SeasonStore.shared.busyTimes(from: .now).map { time in
                WidgetRelevanceAttribute(context: .date(interval: time, kind: .scheduled))
            })
    }
}

private struct NextSessionWatchView: View {
    let entry: OutlookEntry<SessionOutlook>

    @Environment(\.widgetFamily) private var family
    @Colors private var colors: ComplicationColors?

    init(entry: OutlookEntry<SessionOutlook>) {
        self.entry = entry
        _colors = Colors(theme: entry.theme)
    }

    var body: some View {
        NextSessionComplication(outlook: entry.outlook, shape: shape, colors: colors)
            // Only the Smart Stack shows it.
            .containerBackground(entry.theme.field, for: .widget)
            .widgetURL(entry.outlook.session?.race.link)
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
    OutlookEntry(outlook: SeasonStore.shared.outlook(at: .now), theme: .lime)
}
