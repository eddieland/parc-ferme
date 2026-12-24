import ParcFermeKit
import WatchConnectivity
import WidgetKit

/// Receives the theme and the other choices from the iPhone, and keeps them for the app and its complications. The
/// results that were lifted go both ways.
@Observable @MainActor
final class PhoneLink: NSObject {
    private(set) var choices = PhoneChoicesStore.shared.choices
    /// How often a cover was lifted since the app started, here or on the iPhone.
    private(set) var liftCount = 0
    /// As in the iPhone app: a second tap must not lift the cover that comes next.
    private(set) var isResting = false

    override init() {
        super.init()
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Gives the system the time to hand over what woke the app: when this returns, the app can be stopped again.
    func receivePending() async {
        for _ in 0..<50 where WCSession.default.activationState != .activated || WCSession.default.hasContentPending {
            guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
        }
        // The last message can still be on its way from the delegate to `receive(_:)`.
        try? await Task.sleep(for: .milliseconds(100))
    }

    /// Lifts this cover, and tells the iPhone.
    func lift(_ cover: StandingsOutlook.Cover) {
        guard !isResting else { return }
        isResting = true
        if (try? SeasonStore.shared.lift(cover)) == true { showLifted() }
        sendLifted()
        Task {
            try? await Task.sleep(for: .seconds(1))
            isResting = false
        }
    }

    private func receive(_ results: LiftedResults) {
        if (try? SeasonStore.shared.lift(results, at: .now)) == true { showLifted() }
    }

    private func showLifted() {
        liftCount += 1
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Everything that was ever lifted here, so it does not matter if an earlier message was lost.
    nonisolated private func sendLifted() {
        let results = SeasonStore.shared.resultsLiftedHere
        // It fails before the session is active, and is then sent once it is.
        if !results.isEmpty { try? WCSession.default.updateApplicationContext(results.message) }
    }

    private func receive(_ choices: PhoneChoices) {
        guard choices != self.choices else { return }
        PhoneChoicesStore.shared.choices = choices
        self.choices = choices
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?
    ) {
        // What came while no app was there to receive it.
        pass(session.receivedApplicationContext)
        sendLifted()
    }

    nonisolated func session(_: WCSession, didReceiveApplicationContext message: [String: Any]) { pass(message) }

    nonisolated private func pass(_ message: [String: Any]) {
        let results = LiftedResults(message: message)
        let choices = PhoneChoices(message: message)
        // Not a `Task`: two of them can swap, and then the older message would stay.
        DispatchQueue.main.async {
            if let results { self.receive(results) }
            if let choices { self.receive(choices) }
        }
    }
}
