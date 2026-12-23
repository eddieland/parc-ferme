import ParcFermeKit
import UIKit
import UserNotifications

/// The app's notifications, as iOS holds them.
struct SystemNotifications: ReminderSystem {
    private var center: UNUserNotificationCenter { .current() }

    func canNotify() async -> Bool { await permission() == .allowed }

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

    func pendingNotifications() async -> [String: Date] {
        let planned = await center.pendingNotificationRequests().filter {
            $0.identifier.hasPrefix(PlannedNotification.idPrefix)
        }
        return Dictionary(
            uniqueKeysWithValues: planned.map { request in
                // Without a next date it is due right now.
                (
                    request.identifier,
                    (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantPast
                )
            })
    }

    func add(_ notification: PlannedNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        // In UTC, so that it comes at the same moment wherever the iPhone is by then.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let time = calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: notification.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: false)
        try await center.add(UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger))
    }

    func removeNotifications(_ ids: Set<String>) async {
        center.removePendingNotificationRequests(withIdentifiers: Array(ids))
    }
}

/// What iOS lets the app do, by the person's own answer.
enum ReminderPermission {
    case notAsked, allowed, refused
}

/// Shows notifications while the app is open too. iOS would drop them.
@MainActor
final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationHandler()

    func start() { UNUserNotificationCenter.current().delegate = self }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
