import ParcFermeKit
import SwiftUI
import WidgetKit

/// The three screens, one below the other: the next session, its weekend and the standings.
struct WatchHome: View {
    let phone: PhoneLink

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var isDimmed
    @State private var upNext = SeasonStore.shared.upNext(at: .now)
    @State private var standings = Self.readStandings()
    @State private var page = Page.next
    /// The table that is open in full.
    @State private var path: [Championship] = []

    private enum Page: Hashable { case next, weekend, standings }

    private var choices: PhoneChoices { phone.choices }

    var body: some View {
        NavigationStack(path: $path) {
            TabView(selection: $page) {
                WatchUpNext(upNext: upNext, theme: choices.theme)
                    .padding(.horizontal)
                    .containerBackground(for: .tabView) { WatchNextSessionBackground(theme: choices.theme) }
                    // The clock is white by itself, which cannot be read on a light field.
                    .toolbarColorScheme(choices.theme.isLight && !isDimmed ? .light : .dark, for: .navigationBar)
                    .tag(Page.next)
                WeekendScreen(outlook: upNext.session)
                    .tag(Page.weekend)
                StandingsScreen(outlooks: standings, phone: phone)
                    .tag(Page.standings)
            }
            .tabViewStyle(.verticalPage)
            .navigationDestination(for: Championship.self) { championship in
                if let outlook = standings[championship] {
                    TableScreen(outlook: outlook, phone: phone).id(championship)
                }
            }
        }
        // The other screens are on black.
        .tint(choices.theme.tint(for: .dark))
        .environment(\.timeZone, upNext.session.timeZone)
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in read() }
        .onOpenURL(perform: open)
        // At once, and not after a request that is under way.
        .onChange(of: phone.liftCount) { read() }
        .task(id: Trigger(phase: scenePhase, choices: choices)) {
            guard scenePhase == .active else { return }
            read()
            if await SeasonUpdater.live.refresh(isOpening: true) {
                read()
                WidgetCenter.shared.reloadAllTimelines()
                WidgetCenter.shared.invalidateRelevance(ofKind: SessionOutlook.widgetKind)
            }
            // After the calendar, which says whether there is a new result.
            if await SeasonUpdater.live.refresh(.standings) {
                read()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        .task(id: upNext) {
            guard let change = upNext.nextChange,
                (try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow))) != nil
            else { return }
            upNext = SeasonStore.shared.upNext(at: max(change, .now))
        }
    }

    /// When to read everything again.
    private struct Trigger: Equatable {
        let phase: ScenePhase
        let choices: PhoneChoices
    }

    private func read() {
        upNext = SeasonStore.shared.upNext(at: .now)
        standings = Self.readStandings()
    }

    /// A tap on a complication: the table that it shows, or the next session.
    private func open(_ link: URL) {
        if let championship = Championship(link: link) {
            page = .standings
            path = [championship]
        } else {
            page = .next
            path = []
        }
    }

    /// The favourites come from the store, and not from `choices`: a task that is still waiting for the network has the
    /// old ones, and could finish last.
    private static func readStandings() -> [Championship: StandingsOutlook] {
        let favourites = PhoneChoicesStore.shared.choices.favourites
        return Dictionary(
            uniqueKeysWithValues: Championship.allCases.map { table in
                (table, SeasonStore.shared.standings(table, at: .now, favourite: favourites[table]))
            })
    }
}

extension SeasonUpdater {
    static let live = SeasonUpdater(
        store: .shared, client: JolpicaClient(userAgent: AppIdentity.current.userAgent))
}
