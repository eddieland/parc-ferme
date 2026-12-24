import ParcFermeKit
import SwiftUI

/// The next race as a poster, and below it the rest of the season.
struct SeasonList: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.timeZone) private var timeZone
    let season: Season
    let now: Date
    let bigRace: BigRaceOutlook?
    /// In the week of the Grand Prix, a race of a series that somebody follows.
    let sharedRace: BigRaceOutlook?
    let showsWidgetHint: Bool

    var body: some View {
        let theme = themes.theme.onScreen(in: colorScheme)
        // The season starts with the race that is next, which is the poster. What is over comes last, the latest first.
        let outlook = season.outlook(at: now)
        let next = outlook.session?.race
        let coming = season.races.filter { !$0.isOver(at: now) && $0.id != next?.id }
        let past = Array(season.races.filter { $0.isOver(at: now) }.reversed())
        List {
            Group {
                Group {
                    if let next {
                        NavigationLink(value: HomeView.Screen.race(next.id)) {
                            VStack(alignment: .leading, spacing: 0) {
                                poster(theme)
                                NextRaceDetails(race: next, isUnderWay: outlook.isUnderWay)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                    } else {
                        poster(theme)
                    }
                }
                .listRowSeparator(.hidden, edges: .top)
                if let bigRace {
                    NavigationLink(value: HomeView.Screen.bigRace(bigRace.race.id)) { BigRaceRow(outlook: bigRace) }
                        .navigationLinkIndicatorVisibility(.hidden)
                } else if let sharedRace {
                    NavigationLink(value: HomeView.Screen.bigRace(sharedRace.race.id)) {
                        SharedRaceRow(outlook: sharedRace)
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                }
                StartNewsSection()
                AlarmSection()
                if showsWidgetHint {
                    Text("To add the widget, touch and hold the Home Screen, then tap the brush and Add Widget.")
                        .font(.footnote)
                }
                if !coming.isEmpty { PosterHeading(text: "\(String(season.year)) season") }
                ForEach(coming) { race in
                    NavigationLink(value: HomeView.Screen.race(race.id)) { RaceRow(race: race, accent: theme.accent) }
                        .navigationLinkIndicatorVisibility(.hidden)
                }
                if !past.isEmpty {
                    PosterHeading(text: "Past races")
                    ForEach(past) { race in
                        NavigationLink(value: HomeView.Screen.race(race.id)) {
                            PastRaceRow(
                                name: race.name, dates: race.dateText(in: timeZone),
                                isCancelled: race.status == .cancelled)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                    }
                }
                footer
            }
            .posterRow(theme)
            PosterFoot(theme: theme)
                .listRowInsets(EdgeInsets())
                .listRowBackground(theme.field)
                .listRowSeparator(.hidden)
        }
        .posterTitle(themes.theme.line)
        .posterScreen()
    }

    private func poster(_ theme: Theme) -> some View {
        SeasonPoster(theme: theme, season: season, now: now)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if season.isOver(at: now) {
                Text("The \(String(season.year)) season is over. The next one appears here when its calendar is out.")
            }
            SourceText(source: season.source)
            Text("Unofficial. Not associated with Formula 1.")
        }
        .font(.footnote)
        .listRowSeparator(.hidden, edges: .bottom)
    }
}

/// What the poster does not say about its race.
private struct NextRaceDetails: View {
    let race: Race
    /// The poster then says which session is on, in place of when the race is.
    let isUnderWay: Bool

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(facts.joined(separator: " · "))
            // VoiceOver has it from the poster already, if that says the race's time.
            if race.status == .scheduled { RaceTimeLabels(race: race, isOwnSpoken: isUnderWay) }
            if let note = race.note { Text(note) }
        }
        .font(.subheadline)
        .quiet()
    }

    private var facts: [String] {
        var facts = [race.dateText(in: timeZone)]
        if isUnderWay { facts.append(String(localized: "Race \(race.raceTimeText(in: timeZone))")) }
        if race.isSprintWeekend { facts.append(String(localized: "Sprint")) }
        return facts
    }
}

/// Whether the race's time is the viewer's own, and whether it is at night.
private struct RaceTimeLabels: View {
    let race: Race
    var isOwnSpoken = true

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        if race.sessions.last(where: { $0.kind == .race })?.own != nil {
            OwnTimeLabel().accessibilityHidden(!isOwnSpoken)
        }
        if let night = race.raceTime?.start?.nightName(in: timeZone) { NightLabel(night: night) }
    }
}

/// A race that comes after the next one.
private struct RaceRow: View {
    let race: Race
    let accent: Color

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        PosterDayRow(day: day, country: race.status == .cancelled ? nil : race.country) {
            title
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .accessibilityHidden(true)
            Text(race.locality)
                .strikethrough(race.status == .cancelled)
                .font(.posterTitle)
                // In a list, the inner stack would cut a long name at the largest text size.
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(race.spokenName(withPlace: true))
            Group {
                // Very large text leaves no room for the flag.
                if textSize.isAccessibilitySize { Text(race.country).accessibilityHidden(true) }
                Text(facts.joined(separator: " · "))
                    .accessibilityLabel(spokenFacts.joined(separator: ", "))
                if race.status == .scheduled { RaceTimeLabels(race: race) }
                if let note = race.note, race.status != .cancelled { Text(note) }
            }
            .font(.subheadline)
            .quiet()
        }
        .accessibilityElement(children: .combine)
    }

    /// With the month alone beside the tall figures of the day, and with the dates where those are left out.
    private var title: Text {
        if textSize.isAccessibilitySize { return Text("\(dates) · \(race.shortName)") }
        guard let day else { return Text(race.shortName) }
        return Text("\(Text(day, format: Date.FormatStyle(timeZone: timeZone).month())) · \(race.shortName)")
    }

    private var day: Date? { race.raceTime?.day(in: timeZone).noon(in: timeZone) }
    private var dates: String { race.dateText(in: timeZone) }

    private var facts: [String] {
        let status =
            switch race.status {
            case .scheduled: race.raceTimeText(in: timeZone)
            case .notConfirmed: String(localized: "Not confirmed")
            case .cancelled: String(localized: "Cancelled")
            }
        return [status] + sprint
    }

    private var spokenFacts: [String] {
        let race = race.status == .scheduled ? String(localized: "Race \(facts[0])") : facts[0]
        return [dates, race] + sprint
    }

    private var sprint: [String] { race.isSprintWeekend ? [String(localized: "Sprint")] : [] }
}

/// A race that is over: its name and its dates.
struct PastRaceRow: View {
    let name: String
    let dates: String
    let isCancelled: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                title.lineLimit(1)
                Spacer(minLength: 8)
                when
            }
            VStack(alignment: .leading, spacing: 2) {
                title
                when
            }
        }
        .quiet()
        .accessibilityElement(children: .combine)
    }

    private var title: some View { Text(name).strikethrough(isCancelled) }
    private var when: Text { isCancelled ? Text("Cancelled") : Text(dates) }
}

/// Where the calendar comes from. The API's license asks for the credit.
struct SourceText: View {
    let source: Season.Source

    var body: some View {
        switch source {
        case .bundled(let day):
            Text(
                """
                Calendar and times as published by the FIA on \
                \(day.noon(in: .current), format: .dateTime.day().month().year()).
                """)
        case .api(let date):
            Text(
                """
                Race data adapted from [Jolpica F1](https://github.com/jolpica/jolpica-f1), \
                [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). \
                Updated \(date, format: .dateTime.day().month().hour().minute()).
                """)
        }
    }
}
