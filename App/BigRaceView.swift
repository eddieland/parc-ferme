import ParcFermeKit
import SwiftUI

/// The big race that comes before the next Grand Prix, on the home screen.
struct BigRaceRow: View {
    let outlook: BigRaceOutlook

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BigRaceName(race: outlook.race)
            outlook.headline
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.tint)
            outlook.when
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct BigRaceName: View {
    let race: BigRace

    var body: some View {
        FlaggedText(Text(race.name), country: race.country)
            .font(.headline)
            // In a list, the inner stack would cut a long name at the largest text size.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement()
            .accessibilityLabel("\(race.name), \(race.country)")
    }
}

/// One big race: when it is, where, and the organiser's page that says so.
struct BigRaceView: View {
    let outlook: BigRaceOutlook

    private var race: BigRace { outlook.race }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    FlaggedText(Text("\(race.locality), \(race.country)"), country: race.country)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement()
                        .accessibilityLabel("\(race.locality), \(race.country)")
                    if !outlook.isOver {
                        outlook.headline
                            .monospacedDigit()
                            .fontWeight(.semibold)
                            .foregroundStyle(.tint)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Section {
                LabeledContent("Date") { race.dateText(in: outlook.timeZone) }
                if let start = race.startTimeText(in: outlook.timeZone) {
                    LabeledContent("Start") {
                        VStack(alignment: .trailing, spacing: 2) {
                            start
                            if let there = race.trackTimeText(in: outlook.timeZone) {
                                Text(there).font(.footnote)
                            }
                        }
                    }
                }
                if let length = race.lengthText { LabeledContent("Length") { Text(length) } }
            } footer: {
                if race.isMissingTime {
                    Text("The organiser has not published a start time yet. The date is the one at the track.")
                }
            }
            Section {
                ForEach(race.sources, id: \.self) { page in
                    Link(page.host() ?? page.absoluteString, destination: page)
                }
            } header: {
                Text("From the organiser")
            } footer: {
                Text(
                    """
                    Read on \(race.read.noon(in: .current), format: .dateTime.day().month().year()). The date can \
                    change after that. Unofficial, and not associated with the race.
                    """)
            }
        }
        .navigationTitle(race.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Every race of the list that is not over.
struct BigRaceList: View {
    let now: Date

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let races = BigRace.bundled.filter { !$0.isOver(at: now) }
        List {
            Section {
                ForEach(races) { race in
                    NavigationLink(value: HomeView.Screen.bigRace(race.id)) {
                        VStack(alignment: .leading, spacing: 2) {
                            BigRaceName(race: race)
                            race.dateText(in: timeZone)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } footer: {
                if !races.isEmpty { Text("In the week of a Grand Prix, only the Grand Prix shows.") }
            }
        }
        .overlay {
            if races.isEmpty { ContentUnavailableView("No more races in this list", systemImage: "calendar") }
        }
        .navigationTitle("Great races")
        .navigationBarTitleDisplayMode(.inline)
    }
}
