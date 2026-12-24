import ParcFermeKit
import SwiftUI

/// Both championships as a poster, with the same data and labels as the widget.
struct StandingsView: View {
    @Binding var championship: Championship
    let isFetching: Bool

    @Environment(StandingsModel.self) private var standings
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = themes.theme.onScreen(in: colorScheme)
        Group {
            if let outlook = standings.outlooks[championship], let label = outlook.label {
                List {
                    Group {
                        if let cover = outlook.cover { CoverRow(cover: cover, hasTable: true, theme: theme) }
                        PosterHeading(text: Text(label.text))
                    }
                    .posterRow(theme)
                    ForEach(outlook.rows) { row in
                        let isLeader = row.position == 1
                        StandingsRow(row: row, championship: championship, isFilled: isLeader)
                            .posterRow(theme, isFilled: isLeader)
                    }
                    Group {
                        if label.isFinal, outlook.cover == nil {
                            PosterNote { Text("The next season appears here after its first result.") }
                        }
                        if let date = outlook.fetchedAt { PosterNote { SourceText(source: .api(date)) } }
                    }
                    .posterRow(theme)
                    .listRowSeparator(.hidden, edges: .bottom)
                }
                // Each table opens at its top, where the label says which season it is.
                .id(championship)
            } else if let cover = standings.outlooks[championship]?.cover {
                List { CoverRow(cover: cover, hasTable: false, theme: theme).posterRow(theme) }
            } else if isFetching {
                ProgressView("Fetching the standings")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "No standings yet", systemImage: "list.number",
                    description: Text("Nothing has been fetched on this iPhone. Go online and open the app again."))
            }
        }
        .safeAreaBar(edge: .top) {
            ChampionshipPicker(championship: $championship, theme: theme)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        .posterTitle(String(localized: "Standings"))
        .posterScreen()
    }
}

/// The two tables, with the chosen one on the accent. The system's segmented picker mixes a fill of its own, on which
/// its text is hard to read in some themes.
private struct ChampionshipPicker: View {
    @Binding var championship: Championship
    let theme: Theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Championship.allCases, id: \.self) { choice in
                let isChosen = choice == championship
                Button {
                    championship = choice
                } label: {
                    Text(choice.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(isChosen ? theme.field : theme.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isChosen ? theme.accent : theme.field)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(choice.name) }
            }
        }
        .clipShape(.capsule)
        .overlay { Capsule().strokeBorder(theme.accent, lineWidth: 2) }
        // It stays above the list, so it must leave room for it, like the system's bars.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Standings")
    }
}

/// What is still covered, and the one button that lifts it.
private struct CoverRow: View {
    let cover: StandingsOutlook.Cover
    let hasTable: Bool
    let theme: Theme

    @Environment(StandingsModel.self) private var standings
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(cover.title)
                        .font(.posterTitle)
                        .accessibilityAddTraits(.isHeader)
                    Text(cover.explanation(hasTable: hasTable))
                        .font(.subheadline)
                        .quiet()
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Very large text needs the width.
                if !textSize.isAccessibilitySize {
                    PosterCar(theme: theme, stage: .covered)
                        .frame(width: 132)
                        .padding(.vertical, 8)
                }
            }
            .accessibilityElement(children: .combine)
            if cover.canLift {
                Button(cover.action) { standings.lift(cover) }
                    .buttonStyle(.poster)
                    .disabled(standings.isResting)
                    .accessibilityLabel(Text(cover.spokenAction))
            }
        }
    }
}

private struct StandingsRow: View {
    let row: StandingsOutlook.Row
    let championship: Championship
    let isFilled: Bool

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .title) private var size = 38

    var body: some View {
        // Very large text has no room for the points beside the name.
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            HStack(alignment: textSize.isAccessibilitySize ? .firstTextBaseline : .center, spacing: 10) {
                row.positionText
                    .font(.poster(size: size))
                    .fixedSize()
                    // Without the room that the font leaves above and below its figures.
                    .frame(minWidth: size * 0.95, alignment: .leading)
                    .frame(height: size * 0.8)
                // Very large text needs the width, and the team is there in words.
                if !textSize.isAccessibilitySize { TeamMarks(row.plates, axis: .vertical) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.fullName)
                        .font(.headline)
                    if championship == .drivers {
                        Text(row.teamText)
                            .font(.subheadline)
                            .opacity(paleness)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                row.pointsText
                    .font(.posterTitle)
                row.gapText?
                    .font(.subheadline)
                    .opacity(paleness)
            }
            .fixedSize()
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.description(championship))
    }

    /// Full on the accent, where a paler text would be hard to read.
    private var paleness: Double { isFilled ? 1 : Theme.quietOpacity }
}
