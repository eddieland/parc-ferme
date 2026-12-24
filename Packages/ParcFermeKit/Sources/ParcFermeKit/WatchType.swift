import SwiftUI

// Nothing that a watch shows gets smaller than Apple's minimum there. Words get shorter before that.

enum WatchType {
    /// Apple's minimum on the watch, in points.
    static let smallest = 12.0

    /// The sizes to try for a text, from the largest.
    static func steps(from size: Double) -> [Double] {
        size > smallest + 1 ? [size, (size + smallest) / 2, smallest] : [size]
    }
}

extension View {
    /// Lets a text of this size shrink to the smallest on a watch.
    func shrinksOnWatch(from size: Double) -> some View {
        minimumScaleFactor(min(1, WatchType.smallest / size))
    }

    /// The same for a text style that has this size at the usual text size.
    func shrinksOnWatch(from size: Double, _ style: Font.TextStyle) -> some View {
        modifier(ShrinksOnWatch(size: size, style: style))
    }
}

private struct ShrinksOnWatch: ViewModifier {
    @ScaledMetric private var size: Double

    init(size: Double, style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    func body(content: Content) -> some View { content.shrinksOnWatch(from: size) }
}

/// A driver's or a team's name as large as it fits, and three letters where even the smallest does not.
struct WatchName: View {
    let row: StandingsOutlook.Row
    let size: Double
    var weight = Font.Weight.semibold

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(WatchType.steps(from: size), id: \.self) { step in
                Text(row.name).font(.system(size: step, weight: weight))
            }
            // A team that is new to the app has only its name here.
            Text(row.code).font(.system(size: size, weight: weight)).shrinksOnWatch(from: size)
        }
    }
}
