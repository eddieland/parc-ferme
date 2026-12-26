import ParcFermeKit
import SwiftUI

/// The next race as a poster, and below it the rest of the season.
struct SeasonList: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.timeZone) private var timeZone
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var selection = HomeSeason.formula1
    @State private var visibleAnchors: Set<HomeSeasonAnchor> = []
    @State private var savedAnchors: [HomeSeason: HomeSeasonAnchor] = [:]
    @State private var restoreAnchor: HomeSeasonAnchor?
    let season: Season
    let now: Date
    let bigRace: BigRaceOutlook?
    /// In the week of the Grand Prix, a race of a series that somebody follows.
    let sharedRace: BigRaceOutlook?
    let showsWidgetHint: Bool
    let followedSeries: Set<BigRace.Series>
    let seriesNow: Date

    var body: some View {
        let theme = themes.theme.onScreen(in: colorScheme)
        let showsPicker = followedSeries.contains(.wec)
        let reportVisibility: ((HomeSeasonAnchor, Bool) -> Void)? = showsPicker ? recordVisibility : nil
        // The season starts with the race that is next, which is the poster. What is over comes last, the latest first.
        let outlook = season.outlook(at: now)
        let coming = season.races.filter { !$0.isOver(at: now) && $0.id != outlook.session?.race.id }
        let past = Array(season.races.filter { $0.isOver(at: now) }.reversed())
        let wec = SeriesRows(
            series: .wec, season: season, now: seriesNow, theme: theme, reportVisibility: reportVisibility)
        let anchors = selection == .wec ? wec.anchors : (coming + past).map { .formulaRace($0.id) } + [.formulaFooter]
        let select: (HomeSeason) -> Void = { choose($0, anchors: anchors) }
        ScrollViewReader { scroll in
            List {
                leadRows(outlook: outlook, theme: theme, reportVisibility: reportVisibility)
                    .posterRow(theme)
                if showsPicker {
                    Section {
                        if selection == .wec {
                            wec
                        } else {
                            formulaRows(coming: coming, past: past, theme: theme, reportVisibility: reportVisibility)
                                .posterRow(theme)
                        }
                    } header: {
                        HomeSeasonPicker(selection: selection, theme: theme, select: select)
                            .id(HomeSeasonAnchor.picker)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(theme.field)
                            .listRowInsets(EdgeInsets())
                    }
                } else {
                    formulaRows(coming: coming, past: past, theme: theme, reportVisibility: nil)
                        .posterRow(theme)
                }
                PosterFoot(theme: theme)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(theme.field)
                    .listRowSeparator(.hidden)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onEnded { drag in
                    let direction = layoutDirection == .leftToRight ? -1.0 : 1.0
                    select(
                        selection.afterSwipe(
                            towardLeading: direction * Double(drag.translation.width),
                            vertical: Double(drag.translation.height)))
                }, including: showsPicker ? .all : .subviews
            )
            .coordinateSpace(HomeSeasonAnchor.listSpace)
            .onChange(of: selection) {
                if let restoreAnchor {
                    let fallback: HomeSeasonAnchor = showsPicker ? .picker : .poster
                    scroll.scrollTo(anchors.contains(restoreAnchor) ? restoreAnchor : fallback, anchor: .top)
                }
                restoreAnchor = nil
            }
            .onChange(of: showsPicker) {
                if !showsPicker, selection == .wec {
                    restoreAnchor = savedAnchors[.formula1] ?? .poster
                    selection = .formula1
                }
            }
        }
        .posterTitle(themes.theme.line)
        .posterScreen()
    }

    private func recordVisibility(_ anchor: HomeSeasonAnchor, _ isVisible: Bool) {
        if isVisible { visibleAnchors.insert(anchor) } else { visibleAnchors.remove(anchor) }
    }

    private func choose(_ requested: HomeSeason, anchors: [HomeSeasonAnchor]) {
        let next = requested.available(in: followedSeries)
        guard next != selection else { return }
        // The shared poster keeps its place while visible. From the schedule, return to the first race in view.
        if !visibleAnchors.contains(.poster), let first = anchors.first(where: visibleAnchors.contains) {
            savedAnchors[selection] = first
            restoreAnchor = savedAnchors[next] ?? .picker
        }
        selection = next
    }

    @ViewBuilder private func leadRows(
        outlook: SessionOutlook, theme: Theme, reportVisibility: ((HomeSeasonAnchor, Bool) -> Void)?
    ) -> some View {
        Group {
            if let next = outlook.session?.race {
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
        .homeSeasonAnchor(.poster, report: reportVisibility)
        if let bigRace {
            NavigationLink(value: HomeView.Screen.bigRace(bigRace.race.id)) { BigRaceRow(outlook: bigRace) }
                .navigationLinkIndicatorVisibility(.hidden)
        } else if let sharedRace {
            NavigationLink(value: HomeView.Screen.bigRace(sharedRace.race.id)) { SharedRaceRow(outlook: sharedRace) }
                .navigationLinkIndicatorVisibility(.hidden)
        }
        StartNewsSection()
        AlarmSection()
        if showsWidgetHint {
            Text("To add the widget, touch and hold the Home Screen, then tap the brush and Add Widget.")
                .font(.footnote)
        }
    }

    @ViewBuilder private func formulaRows(
        coming: [Race], past: [Race], theme: Theme, reportVisibility: ((HomeSeasonAnchor, Bool) -> Void)?
    ) -> some View {
        if !coming.isEmpty { PosterHeading(text: "\(String(season.year)) season") }
        ForEach(coming) { race in
            NavigationLink(value: HomeView.Screen.race(race.id)) { RaceRow(race: race, accent: theme.accent) }
                .navigationLinkIndicatorVisibility(.hidden)
                .homeSeasonAnchor(.formulaRace(race.id), report: reportVisibility)
        }
        if !past.isEmpty {
            PosterHeading(text: "Past races")
            ForEach(past) { race in
                NavigationLink(value: HomeView.Screen.race(race.id)) {
                    PastRaceRow(
                        name: race.name, dates: race.dateText(in: timeZone), isCancelled: race.status == .cancelled)
                }
                .navigationLinkIndicatorVisibility(.hidden)
                .homeSeasonAnchor(.formulaRace(race.id), report: reportVisibility)
            }
        }
        footer.homeSeasonAnchor(.formulaFooter, report: reportVisibility)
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

    /// With the dates where the row leaves out the one at its left.
    private var title: Text {
        textSize.isAccessibilitySize ? Text("\(dates) · \(race.shortName)") : Text(race.shortName)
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
