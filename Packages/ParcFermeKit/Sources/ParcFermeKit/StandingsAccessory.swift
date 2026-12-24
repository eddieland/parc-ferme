import SwiftUI
import WidgetKit

/// The wide Lock Screen shape: which standings, and two rows. It uses only what watchOS also has.
///
/// The rows are the first two, or the leader and the favourite. The sizes are fixed, as in `NextSessionRectangular`.
public struct StandingsRectangular: View {
    let outlook: StandingsOutlook
    var accent: Color?
    /// Above 1 on a large watch.
    var scale = 1.0

    public init(outlook: StandingsOutlook) {
        self.outlook = outlook
    }

    init(outlook: StandingsOutlook, accent: Color?, scale: Double) {
        self.outlook = outlook
        self.accent = accent
        self.scale = scale
    }

    public var body: some View {
        Group {
            if let label = outlook.label {
                VStack(alignment: .leading, spacing: 1) {
                    let season = label.text(with: outlook.cover)
                    let name = Text(outlook.championship.name)
                    // The rows also tell which table it is, so its name goes before the type gets too small.
                    ViewThatFits(in: .horizontal) {
                        Text("\(name) · \(season)")
                        season
                    }
                    .font(.system(size: 13 * scale, weight: .semibold))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(name) · \(label.description(with: outlook.cover))"))
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 6, verticalSpacing: 0) {
                        ForEach(outlook.rows(limit: 2)) { line($0) }
                    }
                }
                .lineLimit(1)
            } else {
                VStack(alignment: .leading) {
                    Text(outlook.emptyTitle)
                        .font(.system(size: 15 * scale, weight: .semibold))
                    Text(outlook.emptyText)
                        .font(.system(size: 13 * scale))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ row: StandingsOutlook.Row) -> some View {
        GridRow {
            row.positionText
                .gridColumnAlignment(.trailing)
            ViewThatFits(in: .horizontal) {
                if outlook.championship == .constructors {
                    Text(row.name)
                    // 12 points is the smallest type on a watch.
                    Text(row.name).font(.system(size: 12 * scale, weight: row.isFavourite ? .heavy : .semibold))
                }
                // Down to 12 points, because one without a code has its name here.
                Text(row.code).minimumScaleFactor(0.71)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            row.pointsText
                .gridColumnAlignment(.trailing)
                .fixedSize()
        }
        .font(.system(size: 17 * scale, weight: row.isFavourite ? .heavy : .semibold))
        .monospacedDigit()
        .accented(row.isFavourite ? accent : nil)
        .widgetAccentable(row.isFavourite)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.description(outlook.championship))
    }
}
