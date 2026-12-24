import ParcFermeKit
import SwiftUI

/// The top of both championships, with the favourite. Each opens in full.
struct StandingsScreen: View {
    let outlooks: [Championship: StandingsOutlook]
    let phone: PhoneLink

    /// Enough for a glance.
    private static let rowCount = 4

    var body: some View {
        // Both tables are saved together, so they have one cover and one label.
        if let outlook = outlooks[.drivers], outlook.label != nil || outlook.cover != nil {
            List {
                if let cover = outlook.cover {
                    CoverSection(cover: cover, label: outlook.label, phone: phone)
                }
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

/// What is still covered, and the one button that lifts it.
private struct CoverSection: View {
    let cover: StandingsOutlook.Cover
    let label: StandingsOutlook.Label?
    let phone: PhoneLink

    var body: some View {
        Section {
            WatchCoverRow(cover: cover, label: label)
                .listRowBackground(Color.clear)
            if cover.canLift {
                Button(cover.action) { phone.lift(cover) }
                    .disabled(phone.isResting)
                    .accessibilityLabel(Text(cover.spokenAction))
            }
        }
    }
}

/// One championship in full.
struct TableScreen: View {
    let outlook: StandingsOutlook
    let phone: PhoneLink

    var body: some View {
        ScrollViewReader { scroll in
            List {
                if let cover = outlook.cover {
                    CoverSection(cover: cover, label: outlook.label, phone: phone)
                }
                Section {
                    ForEach(outlook.rows) { WatchStandingsRow(row: $0, championship: outlook.championship) }
                } header: {
                    if let label = outlook.label {
                        Text(label.text)
                    } else if outlook.cover == nil {
                        Text("No standings yet")
                    }
                }
            }
            // Also when the table or the favourite comes a moment later. A cover, above the rows, comes first.
            .onChange(of: outlook.rows.first(where: \.isFavourite)?.id, initial: true) { _, favourite in
                if let favourite, outlook.cover == nil { scroll.scrollTo(favourite, anchor: .center) }
            }
        }
        .navigationTitle(Text(outlook.championship.name))
    }
}
