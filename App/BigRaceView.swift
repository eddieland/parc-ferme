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
    let race: BigRace
    let timeZone: TimeZone

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var textSize
    /// The home screen's clock is not enough: that one follows what comes first there, and not each race.
    @State private var now = Date.now

    var body: some View {
        let outlook = BigRaceOutlook(race: race, now: now, timeZone: timeZone)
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
                LabeledContent("Date") { race.dateText(in: timeZone) }
                if let start = race.startTimeText(in: timeZone) {
                    LabeledContent("Start") {
                        VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                            start
                            if let there = race.trackTimeText(in: timeZone) {
                                Text(there).font(.footnote)
                            }
                        }
                    }
                }
                if let length = race.lengthText { LabeledContent("Length") { Text(length) } }
            } footer: {
                if race.isMissingTime {
                    Text("This app has no confirmed start time.")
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
                    change after that. Unofficial, and not associated with the organiser.
                    """)
            }
        }
        .navigationTitle(race.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Moment(phase: scenePhase, timeZone: timeZone)) {
            guard scenePhase == .active else { return }
            now = .now
            while let change = BigRaceOutlook(race: race, now: now, timeZone: timeZone).nextChange {
                guard (try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow))) != nil else { return }
                now = max(change, .now)
            }
        }
    }
}

private struct Moment: Equatable {
    let phase: ScenePhase
    let timeZone: TimeZone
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
        .navigationTitle("Weeks without a Grand Prix")
        .navigationBarTitleDisplayMode(.inline)
    }
}
