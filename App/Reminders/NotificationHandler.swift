import ParcFermeKit
import UserNotifications

/// Shows notifications while the app is open too, which iOS would drop, and takes the answers to an offer.
@MainActor
final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationHandler()
    /// Where a notification has the sessions it is about.
    nonisolated static let sessionsKey = "sessions"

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

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter, willPresent _: UNNotification,
        withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        show([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        // Any other tap only opens the app, which shows the offer itself.
        guard let action = Action(rawValue: response.actionIdentifier),
            let data = response.notification.request.content.userInfo[Self.sessionsKey] as? Data,
            let sessions = try? JSONDecoder().decode([SessionReference].self, from: data)
        else { return }
        await answer(action, for: sessions)
    }

    private func answer(_ action: Action, for sessions: [SessionReference]) async {
        switch action {
        case .setAlarm: await reminders?.setAlarms(for: sessions)
        case .noAlarm: await reminders?.removeAlarms(for: sessions)
        }
    }
}
