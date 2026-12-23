import Foundation

/// The part of iOS that holds what is pending. The tests have their own.
public protocol ReminderSystem: Sendable {
    /// Whether iOS lets the app send notifications.
    func canNotify() async -> Bool
    /// The IDs of the notifications that iOS holds for this app now.
    func pendingNotifications() async -> Set<String>
    /// Adds a notification. It takes the place of one with the same ID.
    func add(_ notification: PlannedNotification) async throws
    func removeNotifications(_ ids: Set<String>) async
}

/// Makes what iOS holds match the plan.
public struct ReminderSync: Sendable {
    private let store: ReminderStore
    private let system: any ReminderSystem

    public init(store: ReminderStore, system: any ReminderSystem) {
        self.store = store
        self.system = system
    }

    /// Plans again and changes only what differs. Run it as often as you like, but never two at once.
    ///
    /// It throws if the settings or the record cannot be read, and has changed nothing then.
    @discardableResult
    public func run(season: Season, now: Date, timeZone: TimeZone) async throws -> ReminderPlan {
        let settings = try store.settings()
        var record = try store.record()
        let plan = ReminderPlan(
            season: season, settings: settings, record: record, canNotify: await system.canNotify(), now: now,
            timeZone: timeZone)

        let before = Set(record.notifications)
        let pending = await system.pendingNotifications()
        await system.removeNotifications(pending.subtracting(plan.notifications.map(\.id)))
        record = record.advanced(to: now)
        record.notifications = []
        for notification in plan.notifications {
            if !pending.contains(notification.id) || !before.contains(notification) {
                // One that iOS refuses stays out of the record, and the next run tries it again.
                guard (try? await system.add(notification)) != nil else { continue }
            }
            record.notifications.append(notification)
        }
        try store.save(record)
        return plan
    }
}
