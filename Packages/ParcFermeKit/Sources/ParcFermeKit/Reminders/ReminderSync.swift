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
///
/// The app and the widget extension each have one. They take turns through the store.
public struct ReminderSync: Sendable {
    /// Why a widget leaves everything as it is.
    enum LeftToTheApp: Error {
        /// The app has not planned yet, or it had nothing to plan.
        case nothingPlanned
        /// The widget does not see everything that the app has planned. Whatever it adds could then come twice.
        case notAllSeen
        /// iOS does not let the widget set an alarm. A notification instead could be missed at night.
        case alarmRefused
        case noSeason
    }

    /// How long the app waits for its turn: until even a process that iOS has suspended must have lost it.
    private static let patience = 2 * ReminderTurn.length
    /// How long a widget waits. iOS gives it only seconds, and its next timeline tries again.
    private static let widgetPatience: TimeInterval = 3

    private let store: ReminderStore
    private let system: any ReminderSystem
    private let clock: @Sendable () -> Date

    /// `clock` is for the turns. Tests pass their own.
    public init(
        store: ReminderStore, system: any ReminderSystem, clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.system = system
        self.clock = clock
    }

    /// Plans again and changes only what differs. Run it as often as you like. Only one run at a time goes on, also
    /// across processes.
    ///
    /// - Parameters:
    ///   - now: the time.
    ///   - timeZone: where the person is.
    ///   - isOpen: whether the person is looking at the app, so that it can show a change to an alarm itself.
    ///   - dismissed: the changes that they have read.
    ///   - read: the news that they have read.
    ///   - season: reads the season to plan for. Only called when it is this run's turn, so that it is the latest.
    /// - Returns: what is planned now, or nil if there is no season.
    /// - Throws: if the settings, the record or the alarms cannot be read, and nothing has changed then. Also if the
    ///   new record cannot be saved. The next run then goes by what iOS holds.
    @discardableResult
    public func run(
        now: Date, timeZone: TimeZone, isOpen: Bool, dismissed: [AlarmChange] = [], read: [StartNews] = [],
        season: @Sendable () throws -> Season?
    ) async throws -> ReminderPlan? {
        try await inTurn(waiting: Self.patience) { turn in
            guard let season = try season() else { return nil }
            var record = try store.record()
            record.read(news: read, changes: dismissed)
            record.access = ReminderAccess(
                canNotify: await system.canNotify(), canSetAlarms: await system.canSetAlarms())
            let planner = Planner(
                season: season, settings: try store.settings(), isOpen: isOpen, now: now, timeZone: timeZone)
            return try await apply(planner, record, turn: turn)
        }
    }

    /// The same for a widget, which can know of a change hours before the app runs again.
    ///
    /// It does nothing if the last plan was made for this calendar. It also leaves everything to the app unless it sees
    /// all that the app has planned: what iOS lets a widget do is not written down anywhere.
    @discardableResult
    public func catchUp(
        now: Date, timeZone: TimeZone, season: @Sendable () throws -> Season?
    ) async throws -> ReminderPlan? {
        try await inTurn(waiting: Self.widgetPatience) { turn in
            guard let season = try season() else { throw LeftToTheApp.noSeason }
            let record = try store.record()
            guard case .api(let fetched) = season.source, fetched > record.planned ?? .distantPast else { return nil }
            let notifications = record.notifications.filter { $0.fireDate > now }
            let alarms = record.alarms.filter { $0.fireDate > now }
            guard record.access != nil, !(notifications.isEmpty && alarms.isEmpty) else {
                throw LeftToTheApp.nothingPlanned
            }
            let (pending, pendingAlarms) = (await system.pendingNotifications(), try await system.pendingAlarms())
            guard notifications.allSatisfy({ pending[$0.id] != nil }),
                alarms.allSatisfy({ pendingAlarms.contains($0.id) })
            else { throw LeftToTheApp.notAllSeen }
            let planner = Planner(
                season: season, settings: try store.settings(), isOpen: false, now: now, timeZone: timeZone,
                isWidget: true)
            return try await apply(planner, record, turn: turn)
        }
    }

    /// Waits until nobody else is planning, and then does this.
    private func inTurn(
        waiting patience: TimeInterval, _ work: (UUID) async throws -> ReminderPlan?
    ) async throws -> ReminderPlan? {
        let turn = UUID()
        let start = clock()
        while try !store.takeTurn(turn, at: clock()) {
            // Also if the clock is set back meanwhile.
            guard abs(clock().timeIntervalSince(start)) < patience else { throw ReminderTurn.Unavailable() }
            try await Task.sleep(for: .milliseconds(100))
        }
        defer { store.endTurn(turn) }
        return try await work(turn)
    }

    /// What a plan is made from, besides the record and what iOS allows.
    private struct Planner {
        let season: Season
        let settings: ReminderSettings
        let isOpen: Bool
        let now: Date
        let timeZone: TimeZone
        var isWidget = false

        func plan(_ record: ReminderRecord, _ access: ReminderAccess) -> ReminderPlan {
            ReminderPlan(
                season: season, settings: settings, record: record, access: access, isOpen: isOpen, now: now,
                timeZone: timeZone)
        }
    }

    private func apply(_ planner: Planner, _ saved: ReminderRecord, turn: UUID) async throws -> ReminderPlan {
        let pending = await system.pendingNotifications()
        var record = saved.corrected(by: pending)
        var pendingAlarms = try await system.pendingAlarms()
        var access = saved.access ?? ReminderAccess(canNotify: false, canSetAlarms: false)
        var plan = planner.plan(record, access)
        // The new alarms come before the old ones go, so that there is no moment without one. When iOS refuses one, the
        // plan has a notification instead.
        while let alarm = plan.alarms.first(where: { !pendingAlarms.contains($0.id) }) {
            try store.keepTurn(turn, at: clock())
            do {
                try await system.setAlarm(alarm)
                pendingAlarms.insert(alarm.id)
            } catch {
                if planner.isWidget { throw LeftToTheApp.alarmRefused }
                access.refused.insert(alarm.id)
                plan = planner.plan(record, access)
            }
        }
        record = record.advanced(to: planner.now, canNotify: access.canNotify).renamed(for: planner.season)
        record.alarms = plan.alarms
        record.changes = plan.changes
        record.suspended = plan.suspended
        record.told = plan.told
        // Saved before the old alarms go. If the app is ended in between, none that is gone can pass for one that rang.
        try store.keepTurn(turn, at: clock(), saving: record)
        for id in pendingAlarms.subtracting(plan.alarms.map(\.id)) {
            try store.keepTurn(turn, at: clock())
            await system.cancelAlarm(id)
        }
        record.notifications = try await apply(
            plan.notifications, before: record.notifications, pending: pending, turn: turn)
        // Only now, so that a run that was cut short is made up for.
        if case .api(let fetched) = planner.season.source { record.planned = fetched } else { record.planned = nil }
        try store.keepTurn(turn, at: clock(), saving: record)
        return plan
    }

    /// Returns the notifications that iOS holds now.
    private func apply(
        _ planned: [PlannedNotification], before: [PlannedNotification], pending: [String: Date], turn: UUID
    ) async throws -> [PlannedNotification] {
        let before = Dictionary(before.map { ($0.id, $0) }) { $1 }
        try store.keepTurn(turn, at: clock())
        await system.removeNotifications(Set(pending.keys).subtracting(planned.map(\.id)))
        var result: [PlannedNotification] = []
        for notification in planned {
            let held = pending[notification.id] == nil ? nil : before[notification.id]
            if held == notification {
                result.append(notification)
                continue
            }
            try store.keepTurn(turn, at: clock())
            do {
                try await system.add(notification)
                result.append(notification)
            } catch {
                // iOS refused it, so it still has the old one, if there was one. The next run tries again.
                if let held { result.append(held) }
            }
        }
        return result
    }
}
