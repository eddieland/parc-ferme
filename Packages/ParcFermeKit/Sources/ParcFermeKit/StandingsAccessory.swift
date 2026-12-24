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
    var isOnWatch = false

    public init(outlook: StandingsOutlook) {
        self.outlook = outlook
    }

    init(outlook: StandingsOutlook, accent: Color?, scale: Double) {
        self.outlook = outlook
        self.accent = accent
        self.scale = scale
        isOnWatch = true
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
            name(of: row)
                .frame(maxWidth: .infinity, alignment: .leading)
            row.pointsText
                .gridColumnAlignment(.trailing)
                .fixedSize()
        }
        .font(.system(size: 17 * scale, weight: weight(of: row)))
        .monospacedDigit()
        .accented(row.isFavourite ? accent : nil)
        .widgetAccentable(row.isFavourite)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.description(outlook.championship))
    }

    private func weight(of row: StandingsOutlook.Row) -> Font.Weight { row.isFavourite ? .heavy : .semibold }

    @ViewBuilder private func name(of row: StandingsOutlook.Row) -> some View {
        let text = Text(outlook.championship == .drivers ? row.code : row.name)
        if !isOnWatch {
            text.minimumScaleFactor(0.7)
        } else if outlook.championship == .drivers {
            text.shrinksOnWatch(from: 17 * scale)
        } else {
            WatchName(row: row, size: 17 * scale, weight: weight(of: row))
        }
    }
}
