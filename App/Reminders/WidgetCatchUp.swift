import OSLog
import ParcFermeKit

extension ReminderSync {
    /// Lets the alarms and notifications follow a calendar that a widget has fetched, before the app runs again.
    ///
    /// Every widget on the iPhone calls this after its fetch. Mostly there is nothing to do. It returns after some
    /// seconds in any case, because iOS might not answer, and the widget must show the new start.
    static func catchUpInWidget() async {
        let (ends, end) = AsyncStream.makeStream(of: Void.self)
        Task {
            await catchUp()
            end.finish()
        }
        Task {
            try? await Task.sleep(for: .seconds(5))
            end.finish()
        }
        for await _ in ends { continue }
    }

    private static func catchUp() async {
        do {
            try await ReminderSync(store: .shared, system: SystemReminders())
                .catchUp(timeZone: .current) {
                    try ReminderMoment(
                        season: SeasonStore.shared.readableSeason(at: .now), bigRaces: BigRaceStore.shared.races,
                        now: .now, hiddenBigRaces: BigRaceStore.shared.hidden)
                }
        } catch {
            // Then the app does it, when it runs again.
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "reminders")
                .info("The widget left the reminders to the app: \(error)")
        }
    }
}
