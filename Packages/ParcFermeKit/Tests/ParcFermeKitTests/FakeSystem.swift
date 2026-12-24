import Foundation
import Testing

@testable import ParcFermeKit

/// Stands in for what iOS holds.
actor FakeSystem: ReminderSystem {
    private(set) var notifications: [String: PlannedNotification] = [:]
    private(set) var added = 0
    private(set) var alarms: [UUID: SessionAlarm] = [:]
    private var refuses = false
    private var alarmLimit = Int.max
    private var allowsAlarms = true
    private var allowsNotifications = true
    private var interruption: (@Sendable () async -> Void)?

    func refuse(_ refuses: Bool) { self.refuses = refuses }
    func forget(_ id: String) { notifications[id] = nil }
    func limitAlarms(to limit: Int) { alarmLimit = limit }
    func allowAlarms(_ allows: Bool) { allowsAlarms = allows }
    func allowNotifications(_ allows: Bool) { allowsNotifications = allows }
    func loseAlarms() { alarms = [:] }
    /// Does this in the middle of a run, once: just before the next change.
    func interrupt(_ work: @escaping @Sendable () async -> Void) { interruption = work }

    private func change() async {
        let work = interruption
        interruption = nil
        await work?()
    }

    func canNotify() -> Bool { allowsNotifications }
    func pendingNotifications() -> [String: Date] { notifications.mapValues(\.fireDate) }

    func add(_ notification: PlannedNotification) async throws {
        await change()
        if refuses { throw CocoaError(.featureUnsupported) }
        notifications[notification.id] = notification
        added += 1
        // What iOS would do without a word.
        #expect(notifications.count <= 64)
    }

    func removeNotifications(_ ids: Set<String>) { notifications = notifications.filter { !ids.contains($0.key) } }

    func canSetAlarms() -> Bool { allowsAlarms }
    func pendingAlarms() -> Set<UUID> { Set(alarms.keys) }

    func setAlarm(_ alarm: SessionAlarm) async throws {
        await change()
        // As iOS does with an ID that it has already.
        guard allowsAlarms, alarms[alarm.id] == nil, alarms.count < alarmLimit else {
            throw CocoaError(.featureUnsupported)
        }
        alarms[alarm.id] = alarm
        added += 1
    }

    func cancelAlarm(_ id: UUID) { alarms[id] = nil }

    /// Lets time pass until this moment. Returns the notifications that have come.
    func pass(until now: Date) -> [PlannedNotification] {
        let due = notifications.values.filter { $0.fireDate <= now }.sorted { $0.fireDate < $1.fireDate }
        for notification in due { notifications[notification.id] = nil }
        alarms = alarms.filter { $0.value.fireDate > now }
        return allowsNotifications ? due : []
    }
}
