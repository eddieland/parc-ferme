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
    /// How far a team's name can shrink. The smallest watch is the one place where "Aston Martin" needs it below 11
    /// points, beside a number with four digits.
    var smallestName = 0.7

    public init(outlook: StandingsOutlook) {
        self.outlook = outlook
    }

    init(outlook: StandingsOutlook, accent: Color?, scale: Double) {
        self.outlook = outlook
        self.accent = accent
        self.scale = scale
        smallestName = 0.6
    }

    public var body: some View {
        Group {
            if let label = outlook.label {
                VStack(alignment: .leading, spacing: 1) {
                    let title = Text("\(Text(outlook.championship.name)) · \(Text(label.text))")
                    // The rows also tell which table it is, so its name goes before the type gets too small.
                    ViewThatFits(in: .horizontal) {
                        title
                        Text(label.text)
                    }
                    .font(.system(size: 13 * scale, weight: .semibold))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 6, verticalSpacing: 0) {
                        ForEach(outlook.rows(limit: 2)) { line($0) }
                    }
                }
                .lineLimit(1)
            } else {
                VStack(alignment: .leading) {
                    Text("Nothing fetched yet")
                        .font(.system(size: 15 * scale, weight: .semibold))
                    Text("Go online and open the app.")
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
            Text(outlook.championship == .drivers ? row.code : row.name)
                .minimumScaleFactor(smallestName)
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
