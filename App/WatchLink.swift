import ParcFermeKit
import WatchConnectivity
import WidgetKit

/// Sends the theme and the other choices to the watch app, if there is one, and when the calendar last changed. The
/// watch fetches everything else itself. The results that were lifted go both ways.
@MainActor
final class WatchLink: NSObject {
    static let shared = WatchLink()

    private var standings: StandingsModel?

    /// Does nothing on a device that cannot have a watch.
    func start(_ standings: StandingsModel) {
        self.standings = standings
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Sends the choices as they are now. Only the latest matter, so a new message replaces one that is still waiting.
    func send() async {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isPaired,
            WCSession.default.isWatchAppInstalled
        else { return }
        let last = PhoneChoices(message: WCSession.default.applicationContext)
        let favourites = await favourites(last: last?.favourites ?? [:])
        // The time makes each message a new one: the system drops one that equals the last, but a watch app that was
        // installed again has not seen that.
        let choices = PhoneChoices(
            theme: ThemeStore.shared.theme, favourites: favourites, showsBigRaces: BigRaceStore.shared.isOn,
            followedSeries: BigRaceStore.shared.followed,
            sessions: try? SeasonStore.shared.choices.choices(),
            calendarChange: SeasonStore.shared.lastCalendarChange(at: .now))
        var message = choices.message
        message.merge(SeasonStore.shared.liftedResults(at: .now).message) { $1 }
        message["sent"] = Date.now
        // It fails only without a watch app. The next launch sends them again.
        try? WCSession.default.updateApplicationContext(message)
    }

    /// The favourites of the standings widgets on this iPhone, which is where they are chosen.
    private func favourites(last: [Championship: String]) async -> [Championship: String] {
        guard let widgets = try? await WidgetCenter.shared.currentConfigurations() else { return last }
        let intents = widgets.compactMap { $0.widgetConfigurationIntent(of: StandingsIntent.self) }
        return Championship.allCases.reduce(into: [:]) { favourites, championship in
            let chosen = intents.filter { $0.table.championship == championship }.compactMap(\.favourite)
            favourites[championship] = PhoneChoices.favourite(of: chosen, last: last[championship])
        }
    }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?
    ) {
        // What came while the app was not running.
        receive(session.receivedApplicationContext)
        Task { await send() }
    }

    nonisolated func session(_: WCSession, didReceiveApplicationContext message: [String: Any]) { receive(message) }

    nonisolated private func receive(_ message: [String: Any]) {
        guard let results = LiftedResults(message: message) else { return }
        Task { @MainActor in standings?.lift(results) }
    }

    /// Also when the watch app has just been installed.
    nonisolated func sessionWatchStateDidChange(_: WCSession) {
        Task { await send() }
    }

    nonisolated func sessionDidBecomeInactive(_: WCSession) {
        // Another watch is taking over, and `sessionDidDeactivate` follows.
    }

    nonisolated func sessionDidDeactivate(_: WCSession) {
        WCSession.default.activate()
    }
}
