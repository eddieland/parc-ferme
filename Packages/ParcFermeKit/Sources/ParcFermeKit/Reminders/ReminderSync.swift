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

    /// Whether iOS lets the app set alarms.
    func canSetAlarms() async -> Bool
    /// The IDs of the alarms that iOS holds for this app and that have not rung yet.
    ///
    /// It throws if iOS does not tell. That must not pass for none, or each alarm would be set again.
    func pendingAlarms() async throws -> Set<UUID>
    func setAlarm(_ alarm: SessionAlarm) async throws
    func cancelAlarm(_ id: UUID) async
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
    /// - Parameters:
    ///   - season: the season to plan for.
    ///   - bigRaces: the races of other series that may have a reminder.
    ///   - now: the time.
    ///   - timeZone: where the person is.
    ///   - isOpen: whether the person is looking at the app, so that it can show a change to an alarm itself.
    ///   - dismissed: the changes that they have read.
    ///   - read: the news that they have read.
    ///   - accepted: the starts that they have just said yes to an alarm for.
    /// - Returns: what is planned now.
    /// - Throws: if the settings, the record or the alarms cannot be read, and nothing has changed then. Also if the
    ///   new record cannot be saved. The next run then goes by what iOS holds.
    @discardableResult
    public func run(
        season: Season, bigRaces: [BigRace], now: Date, timeZone: TimeZone, isOpen: Bool,
        dismissed: [AlarmChange] = [], read: [StartNews] = [], accepted: [SeenStart] = []
    ) async throws -> ReminderPlan {
        let settings = try store.settings()
        let pending = await system.pendingNotifications()
        var record = try store.record().corrected(by: pending)
        record.read(news: read, changes: dismissed, accepted: accepted)
        var access = ReminderAccess(canNotify: await system.canNotify(), canSetAlarms: await system.canSetAlarms())
        var pendingAlarms = try await system.pendingAlarms()

        func makePlan() -> ReminderPlan {
            ReminderPlan(
                season: season, bigRaces: bigRaces, settings: settings, record: record, access: access, isOpen: isOpen,
                now: now, timeZone: timeZone)
        }
        var plan = makePlan()
        // The new alarms come before the old ones go, so that there is no moment without one. When iOS refuses one, the
        // plan has a notification instead.
        while let alarm = plan.alarms.first(where: { !pendingAlarms.contains($0.id) }) {
            do {
                try await system.setAlarm(alarm)
                pendingAlarms.insert(alarm.id)
            } catch {
                access.refused.insert(alarm.id)
                plan = makePlan()
            }
        }
        record = record.advanced(to: now, canNotify: access.canNotify).renamed(for: season)
        record.alarms = plan.alarms
        record.changes = plan.changes
        record.suspended = plan.suspended
        record.told = plan.told
        // Saved before the old alarms go. If the app is ended in between, none that is gone can pass for one that rang.
        try store.save(record)
        for id in pendingAlarms.subtracting(plan.alarms.map(\.id)) { await system.cancelAlarm(id) }
        record.notifications = await apply(plan.notifications, before: record.notifications, pending: pending)
        try store.save(record)
        return plan
    }

    /// Returns the notifications that iOS holds now.
    private func apply(
        _ planned: [PlannedNotification], before: [PlannedNotification], pending: [String: Date]
    ) async -> [PlannedNotification] {
        let before = Dictionary(before.map { ($0.id, $0) }) { $1 }
        await system.removeNotifications(Set(pending.keys).subtracting(planned.map(\.id)))
        var result: [PlannedNotification] = []
        for notification in planned {
            let held = pending[notification.id] == nil ? nil : before[notification.id]
            do {
                if held != notification { try await system.add(notification) }
                result.append(notification)
            } catch {
                // iOS refused it, so it still has the old one, if there was one. The next run tries again.
                if let held { result.append(held) }
            }
        }
        return result
    }
}
