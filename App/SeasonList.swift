import ParcFermeKit
import SwiftUI

/// The next race as a poster, and below it the rest of the season.
struct SeasonList: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.timeZone) private var timeZone
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var selection: HomeSeason = .formula1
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
    let bigRaceSuggestion: BigRace?

    var body: some View {
        ScrollViewReader { scroll in
            scrollableList(using: scroll)
        }
        .posterTitle(themes.theme.line)
        .posterScreen()
    }

    private var theme: Theme { themes.theme.onScreen(in: colorScheme) }
    private var outlook: SessionOutlook { season.outlook(at: now) }
    private var showsPicker: Bool { followedSeries.contains(.wec) }
    private var swipeMask: GestureMask { showsPicker ? .all : .subviews }

    private var reportVisibility: ((HomeSeasonAnchor, Bool) -> Void)? {
        guard showsPicker else { return nil }
        // Form the closure here so the call to recordVisibility stays on the view's main actor.
        return { anchor, isVisible in recordVisibility(anchor, isVisible) }
    }

    /// The next race has its place on the poster. What is over comes last, the latest first.
    private func comingRaces(excluding posterRace: Race.ID?) -> [Race] {
        season.races.filter { !$0.isOver(at: now) && $0.id != posterRace }
    }

    private var pastRaces: [Race] { Array(season.races.filter { $0.isOver(at: now) }.reversed()) }

    private var wecRows: SeriesRows {
        SeriesRows(series: .wec, season: season, now: seriesNow, theme: theme, reportVisibility: reportVisibility)
    }

    private var selectedAnchors: [HomeSeasonAnchor] {
        if selection == .wec { return wecRows.anchors }
        let races: [Race] = comingRaces(excluding: outlook.session?.race.id) + pastRaces
        let raceAnchors: [HomeSeasonAnchor] = races.map { HomeSeasonAnchor.formulaRace($0.id) }
        return raceAnchors + [.formulaFooter]
    }

    private func scrollableList(using scroll: ScrollViewProxy) -> some View {
        seasonList(outlook: outlook)
            .simultaneousGesture(seasonSwipe, including: swipeMask)
            .coordinateSpace(HomeSeasonAnchor.listSpace)
            .onChange(of: selection) { restorePosition(using: scroll) }
            .onChange(of: showsPicker) { updateSelection() }
    }

    private func seasonList(outlook: SessionOutlook) -> some View {
        List {
            leadRows(outlook: outlook)
                .posterRow(theme)
            scheduleRows(excluding: outlook.session?.race.id)
            PosterFoot(theme: theme)
                .listRowInsets(EdgeInsets())
                .listRowBackground(theme.field)
                .listRowSeparator(.hidden)
        }
    }

    @ViewBuilder private func scheduleRows(excluding posterRace: Race.ID?) -> some View {
        if showsPicker {
            Section {
                if selection == .wec {
                    wecRows
                } else {
                    formulaRows(excluding: posterRace)
                }
            } header: {
                picker
            }
        } else {
            formulaRows(excluding: posterRace)
        }
    }

    private var picker: some View {
        HomeSeasonPicker(selection: selection, theme: theme, select: choose)
            .id(HomeSeasonAnchor.picker)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(theme.field)
            .listRowInsets(EdgeInsets())
    }

    private var seasonSwipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded(finishSwipe)
    }

    private func finishSwipe(_ drag: DragGesture.Value) {
        let direction: Double = layoutDirection == .leftToRight ? -1 : 1
        let towardLeading: Double = Double(drag.translation.width) * direction
        let vertical: Double = .init(drag.translation.height)
        let next: HomeSeason = selection.afterSwipe(towardLeading: towardLeading, vertical: vertical)
        choose(next)
    }

    private func recordVisibility(_ anchor: HomeSeasonAnchor, _ isVisible: Bool) {
        if isVisible { visibleAnchors.insert(anchor) } else { visibleAnchors.remove(anchor) }
    }

    private func choose(_ requested: HomeSeason) {
        let next: HomeSeason = requested.available(in: followedSeries)
        guard next != selection else { return }
        // The shared poster keeps its place while visible. From the schedule, return to the first race in view.
        if !visibleAnchors.contains(.poster), let first = selectedAnchors.first(where: visibleAnchors.contains) {
            savedAnchors[selection] = first
            restoreAnchor = savedAnchors[next] ?? .picker
        }
        selection = next
    }

    private func restorePosition(using scroll: ScrollViewProxy) {
        guard let restoreAnchor else { return }
        self.restoreAnchor = nil
        let fallback: HomeSeasonAnchor = showsPicker ? .picker : .poster
        let target: HomeSeasonAnchor = selectedAnchors.contains(restoreAnchor) ? restoreAnchor : fallback
        scroll.scrollTo(target, anchor: .top)
    }

    private func updateSelection() {
        guard !showsPicker, selection == .wec else { return }
        restoreAnchor = savedAnchors[.formula1] ?? .poster
        selection = .formula1
    }

    @ViewBuilder private func leadRows(outlook: SessionOutlook) -> some View {
        let placement = bigRaceSuggestion.map { suggestion in
            BigRaceSuggestionPlacement(race: suggestion.id, poster: bigRace?.race.id, row: sharedRace?.race.id)
        }
        Group {
            if let next = outlook.session?.race {
                NavigationLink(value: HomeView.Screen.race(next.id)) {
                    VStack(alignment: .leading, spacing: 0) {
                        poster
                        NextRaceDetails(race: next, isUnderWay: outlook.isUnderWay)
                    }
                    .accessibilityElement(children: .combine)
                }
                .navigationLinkIndicatorVisibility(.hidden)
            } else {
                poster
            }
        }
        .listRowSeparator(.hidden, edges: .top)
        .homeSeasonAnchor(.poster, report: reportVisibility)
        if let bigRace {
            bigRaceRow(bigRace.race, asks: placement == .poster) { BigRaceRow(outlook: bigRace) }
        } else if let sharedRace {
            bigRaceRow(sharedRace.race, asks: placement == .row) { SharedRaceRow(outlook: sharedRace) }
        }
        StartNewsSection()
        AlarmSection()
        if placement == .afterNews { suggestionCard(showsRace: true) }
        if showsWidgetHint {
            Text("To add the widget, touch and hold the Home Screen, then tap the brush and Add Widget.")
                .font(.footnote)
        }
    }

    @ViewBuilder private func bigRaceRow<Label: View>(
        _ race: BigRace, asks: Bool, @ViewBuilder label: () -> Label
    ) -> some View {
        let link = NavigationLink(value: HomeView.Screen.bigRace(race.id)) {
            label()
                .frame(minHeight: asks ? 44 : nil)
                .contentShape(.rect)
        }
        .navigationLinkIndicatorVisibility(.hidden)
        if asks {
            VStack(alignment: .leading, spacing: 6) {
                link.buttonStyle(.plain)
                suggestionCard(showsRace: false)
            }
        } else {
            link
        }
    }

    @ViewBuilder private func suggestionCard(showsRace: Bool) -> some View {
        if let bigRaceSuggestion, let start = bigRaceSuggestion.start.start {
            BigRaceSuggestionCard(race: bigRaceSuggestion, start: start, showsRace: showsRace)
        }
    }

    private func formulaRows(excluding posterRace: Race.ID?) -> some View {
        let coming: [Race] = comingRaces(excluding: posterRace)
        let past: [Race] = pastRaces
        return Group {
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
        .posterRow(theme)
    }

    private var poster: SeasonPoster {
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
