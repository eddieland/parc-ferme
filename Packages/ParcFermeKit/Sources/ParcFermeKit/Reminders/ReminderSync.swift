import Foundation

/// The part of iOS that holds what is pending. The tests have their own.
public protocol ReminderSystem: Sendable {
    /// Whether iOS lets the app send notifications.
    func canNotify() async -> Bool
    /// The notifications that iOS holds for this app now: when each comes, by its ID.
    func pendingNotifications() async -> [String: Date]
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
    /// It throws if the settings or the record cannot be read, and has changed nothing then. It also throws if the new
    /// record cannot be saved. The next run then goes by what iOS holds.
    @discardableResult
    public func run(season: Season, now: Date, timeZone: TimeZone) async throws -> ReminderPlan {
        let settings = try store.settings()
        let pending = await system.pendingNotifications()
        var record = try store.record().corrected(by: pending)
        let plan = ReminderPlan(
            season: season, settings: settings, record: record, canNotify: await system.canNotify(), now: now,
            timeZone: timeZone)

        let before = Dictionary(record.notifications.map { ($0.id, $0) }) { $1 }
        await system.removeNotifications(Set(pending.keys).subtracting(plan.notifications.map(\.id)))
        record = record.advanced(to: now)
        record.notifications = []
        for notification in plan.notifications {
            let held = pending[notification.id] == nil ? nil : before[notification.id]
            do {
                if held != notification { try await system.add(notification) }
                record.notifications.append(notification)
            } catch {
                // iOS refused it, so it still has the old one, if there was one. The next run tries again.
                if let held { record.notifications.append(held) }
            }
        }
        try store.save(record)
        return plan
    }
}
