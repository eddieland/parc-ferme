import SwiftUI

/// What the standings widgets show on the Home Screen, without the background.
public struct StandingsCard: View {
    public enum Size: Sendable { case small, medium, large }

    /// What a row shows if it is wide enough.
    private struct Details: OptionSet {
        static let mark = Self(rawValue: 1)
        static let gap = Self(rawValue: 2)
        /// Both marks of a driver who changed teams. Without it, only the last one.
        static let bothMarks = Self(rawValue: 4)

        let rawValue: Int
    }

    let outlook: StandingsOutlook
    let theme: Theme
    let size: Size
    let hasBackground: Bool

    /// Wide enough for "Verstappen".
    @ScaledMetric(relativeTo: .body) private var nameWidth = 88.0

    /// `hasBackground` is as in `NextSessionCard`.
    public init(outlook: StandingsOutlook, theme: Theme, size: Size, hasBackground: Bool = true) {
        self.outlook = outlook
        self.theme = theme
        self.size = size
        self.hasBackground = hasBackground
    }

    public var body: some View {
        Group {
            if let label = outlook.label {
                // As many rows as fit: that depends on the iPhone and on the text size.
                ViewThatFits(in: .vertical) {
                    ForEach((1...mostRows).reversed(), id: \.self) { count in
                        table(label, rows: outlook.rows(limit: count))
                    }
                }
            } else {
                nothingYet
            }
        }
        .foregroundStyle(hasBackground ? theme.text : .primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // A widget cannot grow with its text, so very large text stops where a row no longer fits its width. iOS stops
        // the text of a widget at about the first accessibility size anyway, but not a `ScaledMetric`.
        .dynamicTypeSize(...(size == .small ? .xxLarge : .accessibility1))
    }

    private var mostRows: Int {
        switch size {
        case .small, .medium: 6
        case .large: 14
        }
    }

    private func table(_ label: StandingsOutlook.Label, rows: [StandingsOutlook.Row]) -> some View {
        VStack(alignment: .leading, spacing: size == .small ? 0 : 2) {
            header(label)
            // Without room for all, the least important goes first.
            ViewThatFits(in: .horizontal) {
                if size != .small {
                    lines(rows, showing: [.mark, .gap, .bothMarks])
                    lines(rows, showing: [.mark, .gap])
                }
                lines(rows, showing: .mark)
                lines(rows, showing: [])
            }
        }
        .lineLimit(1)
    }

    private func lines(_ rows: [StandingsOutlook.Row], showing details: Details) -> some View {
        let widest = rows.widest
        return VStack(spacing: 0) {
            ForEach(rows) { row in
                // The favourite can be far below the row above it.
                if row.id == rows.last?.id, skipsRows(rows) {
                    Divider().overlay(hasBackground ? theme.text : .primary).opacity(0.5)
                }
                line(row, widest: widest, showing: details)
                    .padding(.vertical, size == .large ? 1 : 0)
                    // The rows share the height.
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private func header(_ label: StandingsOutlook.Label) -> some View {
        let name = Text(outlook.championship.name)
            .font(size == .small ? .footnote.bold() : size == .medium ? .headline : .title3.bold())
        let season = label.text(with: outlook.cover)
            .font(size == .large ? .subheadline : .footnote)
            .accessibilityLabel(label.description(with: outlook.cover))
        // On two lines rather than in smaller type.
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                name
                Spacer(minLength: 0)
                season
            }
            VStack(alignment: .leading, spacing: 0) {
                name
                season
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func line(
        _ row: StandingsOutlook.Row, widest: (position: Text, points: Text, gap: Text), showing details: Details
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            column(row.positionText, widest: widest.position)
            if outlook.championship == .constructors, size == .small || details.contains(.mark) {
                TeamMarks(row.plates)
            }
            if outlook.championship == .constructors, size == .small {
                // The mark says it all.
                Spacer(minLength: 0)
            } else {
                // Beside the points there is no room for a whole one.
                if size == .small, details.contains(.mark) { TeamMarkFront(plates: row.plates) }
                Text(size == .small ? row.code : row.name)
                    // At the default text size that is still 11 pt.
                    .minimumScaleFactor(0.65)
                    // One long name must not cost every row a column.
                    .frame(idealWidth: size == .small ? nil : nameWidth, maxWidth: .infinity, alignment: .leading)
            }
            if outlook.championship == .drivers, size != .small, details.contains(.mark) {
                TeamMarks(row.plates, most: details.contains(.bothMarks) ? 2 : 1)
            }
            column(row.pointsText, widest: widest.points)
                .fontWeight(.semibold)
            if details.contains(.gap) {
                column(row.gapText ?? Text(verbatim: ""), widest: widest.gap)
                    .font(.footnote)
            }
        }
        .font(.body)
        .fontWeight(row.isFavourite ? .bold : nil)
        .monospacedDigit()
        .foregroundStyle(row.isFavourite && hasBackground ? theme.accent : hasBackground ? theme.text : .primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.description(outlook.championship))
    }

    /// A number at the right edge of a column that is as wide as its widest one in bold.
    ///
    /// A `Grid` does not share out the width well when its rows also share the height.
    private func column(_ text: Text, widest: Text) -> some View {
        ZStack(alignment: .trailingFirstTextBaseline) {
            widest.bold().hidden()
            text
        }
        .fixedSize()
    }

    private var nothingYet: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(outlook.championship.name)
                .font(size == .large ? .title2.bold() : .headline)
            Text(outlook.emptyTitle)
                .font(size == .large ? .title3.bold() : .subheadline.bold())
                .foregroundStyle(hasBackground ? theme.accent : .primary)
            Text(outlook.emptyText)
                .font(size == .large ? .body : .footnote)
            if size == .large {
                ThemeCar(theme: theme, stage: .covered)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .minimumScaleFactor(0.85)
        .accessibilityElement(children: .combine)
    }

    private func skipsRows(_ shown: [StandingsOutlook.Row]) -> Bool {
        shown.count > 1 && outlook.rows.prefix(shown.count) != shown[...]
    }
}
