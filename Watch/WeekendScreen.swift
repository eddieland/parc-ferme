import ParcFermeKit
import SwiftUI

/// Every session of the next race's weekend, where the wearer is.
struct WeekendScreen: View {
    let outlook: SessionOutlook

    var body: some View {
        if let race = outlook.session?.race {
            List {
                if race.status == .notConfirmed {
                    Text("Not confirmed")
                        .listRowBackground(Color.clear)
                }
                ForEach(outlook.days(of: race, in: outlook.timeZone), id: \.first?.id) { sessions in
                    Section {
                        ForEach(sessions) { WatchSessionRow(item: $0, timeZone: outlook.timeZone) }
                    } header: {
                        sessions.first?.session.fullDayText(in: outlook.timeZone)
                    }
                }
            }
            .navigationTitle(race.shortName)
        } else {
            ContentUnavailableView {
                Label {
                    outlook.emptyText
                } icon: {
                    Image(systemName: "calendar")
                }
            }
        }
    }
}
