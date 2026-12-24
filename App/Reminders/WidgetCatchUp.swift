import OSLog
import ParcFermeKit

extension ReminderSync {
    /// Lets the alarms and notifications follow a calendar that a widget has fetched, before the app runs again.
    ///
    /// Every widget on the iPhone calls this after its fetch. Mostly there is nothing to do.
    static func catchUpInWidget() async {
        do {
            try await ReminderSync(store: .shared, system: SystemReminders())
                .catchUp(now: .now, timeZone: .current) { try SeasonStore.shared.readableSeason(at: .now) }
        } catch {
            // Then the app does it, when it runs again.
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "reminders")
                .info("The widget left the reminders to the app: \(error)")
        }
    }
}
