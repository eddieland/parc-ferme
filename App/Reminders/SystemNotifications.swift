import ParcFermeKit
import UIKit
import UserNotifications

/// The app's notifications and alarms together, for the plan.
struct SystemReminders: ReminderSystem {
    let notifications = SystemNotifications()
    let alarms = SystemAlarms()

    func canNotify() async -> Bool { await notifications.permission() == .allowed }
    func pendingNotifications() async -> [String: Date] { await notifications.pending() }
    func add(_ notification: PlannedNotification) async throws { try await notifications.add(notification) }
    func removeNotifications(_ ids: Set<String>) { notifications.remove(ids) }

    func canSetAlarms() -> Bool { alarms.permission() == .allowed }
    func pendingAlarms() throws -> Set<UUID> { try alarms.pending() }
    func setAlarm(_ alarm: SessionAlarm) async throws {
        try await alarms.set(id: alarm.id, title: alarm.title, at: alarm.fireDate)
    }
    func cancelAlarm(_ id: UUID) { alarms.cancel(id) }
}

/// The app's notifications, as iOS holds them.
struct SystemNotifications {
    /// Where a notification has the sessions it is about.
    static let sessionsKey = "sessions"

    private var center: UNUserNotificationCenter { .current() }

    func permission() async -> ReminderPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .refused
        default: .allowed
        }
    }

    /// Shows iOS's question if it has not been answered yet.
    func askPermission() async {
        // If it fails, `permission()` still tells where things stand.
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func pending() async -> [String: Date] {
        var dates: [String: Date] = [:]
        for request in await center.pendingNotificationRequests()
        where request.identifier.hasPrefix(PlannedNotification.idPrefix) {
            // Without a next date it is due right now.
            dates[request.identifier] =
                (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantPast
        }
        return dates
    }

    func add(_ notification: PlannedNotification) async throws {
        if let time = notification.localTime {
            let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: false)
            try await add(notification, id: notification.id, trigger: trigger)
            return
        }
        // In UTC, so that it comes at the same moment wherever the iPhone is by then.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let time = calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: notification.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: false)
        try await add(notification, id: notification.id, trigger: trigger)
    }

    func add(_ notification: PlannedNotification, id: String, trigger: UNNotificationTrigger) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        if notification.kind != .bigRaceSuggestion { content.sound = .default }
        content.categoryIdentifier = notification.kind.rawValue
        if let sessions = try? JSONEncoder().encode(notification.offered) {
            content.userInfo[Self.sessionsKey] = sessions
        }
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func remove(_ ids: Set<String>) {
        center.removePendingNotificationRequests(withIdentifiers: Array(ids))
    }
}

/// What iOS lets the app do, by the person's own answer.
enum ReminderPermission {
    case notAsked, allowed, refused
}
