import ParcFermeKit
import WatchConnectivity
import WidgetKit

/// Receives the theme and the favourites from the iPhone, and keeps them for the complications.
@Observable @MainActor
final class PhoneLink: NSObject {
    private(set) var theme = PhoneChoicesStore.shared.choices.theme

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

    private func receive(_ choices: PhoneChoices) {
        guard choices != PhoneChoicesStore.shared.choices else { return }
        PhoneChoicesStore.shared.choices = choices
        theme = choices.theme
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?
    ) {
        // What came while no app was there to receive it.
        pass(session.receivedApplicationContext)
    }

    nonisolated func session(_: WCSession, didReceiveApplicationContext message: [String: Any]) { pass(message) }

    nonisolated private func pass(_ message: [String: Any]) {
        guard let choices = PhoneChoices(message: message) else { return }
        // Not a `Task`: two of them can swap, and then the older message would stay.
        DispatchQueue.main.async { self.receive(choices) }
    }
}
