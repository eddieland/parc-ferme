import ParcFermeKit
import SwiftUI

/// The season of a series besides Formula 1: the races to come, those that are over, and where the results are.
struct SeriesView: View {
    let series: BigRace.Series
    /// The Formula 1 season, for the Grands Prix of the same weeks.
    let season: Season?
    let now: Date

    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        List {
            SeriesRows(series: series, season: season, now: now, theme: themes.theme.onScreen(in: colorScheme))
        }
        .posterTitle(series.title)
        .posterScreen()
    }
}

/// The same calendar rows on Home and on the series' own screen.
struct SeriesRows: View {
    let series: BigRace.Series
    let season: Season?
    let now: Date
    let theme: Theme
    var reportVisibility: ((HomeSeasonAnchor, Bool) -> Void)?

    private var coming: [BigRace] { series.races.filter { !$0.isOver(at: now) } }
    private var past: [BigRace] { Array(series.races.filter { $0.isOver(at: now) }.reversed()) }

    var anchors: [HomeSeasonAnchor] { (coming + past).map { .wecRace($0.id) } + [.wecFooter] }

    var body: some View {
        Group {
            if let first = coming.first {
                PosterHeading(text: "\(String(first.day.year)) season")
                    .listRowSeparator(.hidden, edges: .top)
                ForEach(coming) { race in
                    NavigationLink(value: HomeView.Screen.bigRace(race.id)) {
                        SeriesRaceRow(race: race, season: season, accent: theme.accent)
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .homeSeasonAnchor(.wecRace(race.id), report: reportVisibility)
                }
            }
            if !past.isEmpty {
                PosterHeading(text: "Past races")
                    .listRowSeparator(coming.isEmpty ? .hidden : .automatic, edges: .top)
                ForEach(past) { race in
                    PastBigRace(race: race)
                        .homeSeasonAnchor(.wecRace(race.id), report: reportVisibility)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Link("Results at \(series.site)", destination: series.results)
                    .buttonStyle(.posterOutline)
                PosterNote { Text("This app shows no results of this series.") }
            }
            .listRowSeparator(.hidden, edges: .bottom)
            .homeSeasonAnchor(.wecFooter, report: reportVisibility)
        }
        .posterRow(theme)
    }
}

extension BigRace.Series {
    /// Its name, short enough for a title.
    var title: String {
        switch self {
        case .wec: String(localized: "World Endurance")
        }
    }

    /// The organiser's site, as people say it.
    fileprivate var site: String {
        let host = results.host() ?? results.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// A race of the series that is still to come, as a row of the season.
private struct SeriesRaceRow: View {
    let race: BigRace
    let season: Season?
    let accent: Color

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        PosterDayRow(day: day, country: race.isCancelled ? nil : race.country) {
            title
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .accessibilityHidden(true)
            Text(race.shortName)
                .strikethrough(race.isCancelled)
                .font(.posterTitle)
                // In a list, the inner stack would cut a long name at the largest text size.
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(spoken)
            Group {
                // Very large text leaves no room for the flag.
                if textSize.isAccessibilitySize { Text(race.country).accessibilityHidden(true) }
                facts
            }
            .font(.subheadline)
            .quiet()
        }
        .accessibilityElement(children: .combine)
    }

    private var day: Date { race.start.day(in: timeZone).noon(in: timeZone) }

    /// The length too, which not every name says.
    private var spoken: Text {
        let name = Text("\(race.name), \(race.country), \(race.dateText(in: timeZone))")
        return race.lengthText.map { Text("\(name), \(Text($0))") } ?? name
    }

    /// The length, with the date where the row leaves out the one at its left. Something that goes on for days has no
    /// length, but its days.
    private var title: Text {
        let dates = Text(race.shortDateText(in: timeZone))
        guard let length = race.lengthText.map({ Text($0) }) else { return dates }
        return textSize.isAccessibilitySize ? Text("\(dates) · \(length)") : length
    }

    /// When it starts, and the Grand Prix that has the same week.
    private var facts: Text {
        if race.isCancelled { return Text("Cancelled") }
        let time = race.startTimeText(in: timeZone) ?? Text("TBC")
        guard let grandPrix = season?.grandPrix(inTheWeekOf: race) else { return time }
        return Text("\(time) · \(grandPrix.shortName) weekend")
    }
}

/// A race of the series that is over. It opens its own screen, which has no result either.
private struct PastBigRace: View {
    let race: BigRace

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        NavigationLink(value: HomeView.Screen.bigRace(race.id)) {
            PastRaceRow(name: race.name, dates: race.shortDateText(in: timeZone), isCancelled: race.isCancelled)
        }
        .navigationLinkIndicatorVisibility(.hidden)
    }
}
