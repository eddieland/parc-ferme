import ParcFermeKit
import SwiftUI

/// Both championships as a plain list, with the same data and labels as the widget.
struct StandingsView: View {
    @Binding var championship: Championship
    let isFetching: Bool

    @Environment(StandingsModel.self) private var standings

    var body: some View {
        Group {
            if let outlook = standings.outlooks[championship], let label = outlook.label {
                List {
                    if let cover = outlook.cover { CoverSection(cover: cover, hasTable: true) }
                    Section {
                        ForEach(outlook.rows) { StandingsRow(row: $0, championship: championship) }
                    } header: {
                        Text(label.text)
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            if label.isFinal, outlook.cover == nil {
                                Text("The next season appears here after its first result.")
                            }
                            if let date = outlook.fetchedAt { SourceText(source: .api(date)) }
                        }
                        .padding(.top, 8)
                    }
                }
                // Each table opens at its top, where the label says which season it is.
                .id(championship)
            } else if let cover = standings.outlooks[championship]?.cover {
                List { CoverSection(cover: cover, hasTable: false) }
            } else if isFetching {
                ProgressView("Fetching the standings")
            } else {
                ContentUnavailableView(
                    "No standings yet", systemImage: "list.number",
                    description: Text("Nothing has been fetched on this iPhone. Go online and open the app again."))
            }
        }
        .navigationTitle("Standings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Standings", selection: $championship) {
                    ForEach(Championship.allCases, id: \.self) { Text($0.name) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
    }
}

/// What is still covered, and the one button that lifts it.
private struct CoverSection: View {
    let cover: StandingsOutlook.Cover
    let hasTable: Bool

    @Environment(StandingsModel.self) private var standings
    @Environment(ThemeModel.self) private var themes
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(cover.title)
                        .font(.headline)
                    Text(cover.explanation(hasTable: hasTable))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Very large text needs the width.
                if !textSize.isAccessibilitySize {
                    ThemeCar(theme: themes.theme, stage: .covered)
                        .frame(width: 88)
                }
            }
            .accessibilityElement(children: .combine)
            if cover.canLift {
                Button(cover.action) { standings.lift(cover) }
                    .disabled(standings.isResting)
                    .accessibilityLabel(Text(cover.spokenAction))
            }
        }
    }
}

private struct StandingsRow: View {
    let row: StandingsOutlook.Row
    let championship: Championship

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // Very large text has no room for the points beside the name.
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                row.positionText
                    .frame(minWidth: 24, alignment: .trailing)
                // Very large text needs the width, and the team is there in words.
                if !textSize.isAccessibilitySize { TeamMarks(row.plates, axis: .vertical) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.fullName)
                        .font(.headline)
                    if championship == .drivers {
                        Text(row.teamText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                row.pointsText
                    .fontWeight(.semibold)
                row.gapText?
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.description(championship))
    }
}
