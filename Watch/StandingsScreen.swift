import ParcFermeKit
import SwiftUI

/// The top of both championships, with the favourite. Each opens in full.
struct StandingsScreen: View {
    let outlooks: [Championship: StandingsOutlook]

    /// Enough for a glance.
    private static let rowCount = 4

    var body: some View {
        if outlooks.values.contains(where: { $0.label != nil }) {
            List {
                ForEach(Championship.allCases, id: \.self) { championship in
                    if let outlook = outlooks[championship], outlook.label != nil {
                        Section {
                            ForEach(outlook.rows(limit: Self.rowCount)) { row in
                                WatchStandingsRow(row: row, championship: championship)
                            }
                            NavigationLink("Show all", value: championship)
                                .foregroundStyle(.tint)
                                .accessibilityLabel(Text("Show all: \(Text(championship.name))"))
                        } header: {
                            Text(championship.name)
                        }
                    }
                }
            }
            .navigationTitle("Standings")
        } else {
            ContentUnavailableView(
                "No standings yet", systemImage: "list.number", description: Text("Go online and open the app again."))
        }
    }
}

/// One championship in full.
struct TableScreen: View {
    let outlook: StandingsOutlook

    var body: some View {
        ScrollViewReader { scroll in
            List {
                Section {
                    ForEach(outlook.rows) { WatchStandingsRow(row: $0, championship: outlook.championship) }
                } header: {
                    if let label = outlook.label { Text(label.text) } else { Text("No standings yet") }
                }
            }
            // Also when the table or the favourite comes a moment later.
            .onChange(of: outlook.rows.first(where: \.isFavourite)?.id, initial: true) { _, favourite in
                if let favourite { scroll.scrollTo(favourite, anchor: .center) }
            }
        }
        .navigationTitle(Text(outlook.championship.name))
    }
}
