import ParcFermeKit
import UserNotifications

/// Shows notifications while the app is open too, which iOS would drop, and takes the answers to an offer.
@MainActor
final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationHandler()

    private enum Action: String {
        case setAlarm, noAlarm
    }

    private var reminders: ReminderModel?

    func start(_ reminders: ReminderModel) {
        self.reminders = reminders
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            category(.offer, yes: "Set alarm", no: "No alarm"),
            category(.offers, yes: "Set alarms", no: "No alarms"),
        ])
    }

    private func category(_ kind: PlannedNotification.Kind, yes: String, no: String) -> UNNotificationCategory {
        UNNotificationCategory(
            identifier: kind.rawValue,
            actions: [
                // It opens the app, which can then ask for permission and show the alarm.
                UNNotificationAction(identifier: Action.setAlarm.rawValue, title: yes, options: .foreground),
                UNNotificationAction(identifier: Action.noAlarm.rawValue, title: no),
            ], intentIdentifiers: [])
    }

    // Apple does not say on which thread iOS calls these two, so they must work on any.

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter, willPresent _: UNNotification,
        withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        show([.banner, .list, .sound])
    }

    /// iOS wants its answer on the main thread. The async form of this method does not promise that.
    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler finish: @escaping () -> Void
    ) {
        let action = Action(rawValue: response.actionIdentifier)
        let data = response.notification.request.content.userInfo[SystemNotifications.sessionsKey] as? Data
        let sessions = data.flatMap { try? JSONDecoder().decode([SessionReference].self, from: $0) }
        let kind = PlannedNotification.Kind(rawValue: response.notification.request.content.categoryIdentifier)
        let opensRace = kind == .bigRaceSuggestion && response.actionIdentifier == UNNotificationDefaultActionIdentifier
        // It is only called once, below.
        nonisolated(unsafe) let finish = finish
        Task { @MainActor in
            if let action, let sessions { await answer(action, for: sessions) }
            if opensRace { reminders?.suggestedRaceToOpen = sessions?.first?.bigRaceID }
            unsafe finish()
        }
    }

    private func answer(_ action: Action, for sessions: [SessionReference]) async {
        switch action {
        case .setAlarm: await reminders?.setAlarms(for: sessions)
        case .noAlarm: await reminders?.removeAlarms(for: sessions)
        }
    }
}
