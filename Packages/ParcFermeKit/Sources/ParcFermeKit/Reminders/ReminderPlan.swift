import Foundation

/// A notification that should be pending.
public struct PlannedNotification: Hashable, Codable, Sendable, Identifiable {
    /// What every ID begins with, so that the app's other notifications can be told apart.
    public static let idPrefix = "plan, "

    /// The same for as long as it is about the same thing, so that a new one replaces the old one.
    public let id: String
    public internal(set) var fireDate: Date
    public let title: String
    public internal(set) var body: String
    /// The sessions it is about.
    let marks: [SessionMark]
}

/// What was pending after the last time the plan was applied, and what has been said since the beginning.
public struct ReminderRecord: Equatable, Codable, Sendable {
    public internal(set) var notifications: [PlannedNotification] = []
    /// The sessions that a notification has come for, with the start they had then.
    var announced: Set<SessionMark> = []

    public init() {
        // Nothing is pending yet.
    }

    /// The record with the times that iOS really holds. They differ if the app was ended before it could save the
    /// record. What iOS still holds for later has not come, whatever the record says.
    func corrected(by pending: [String: Date]) -> Self {
        var record = self
        for index in notifications.indices {
            // iOS keeps whole seconds.
            if let date = pending[notifications[index].id],
                abs(date.timeIntervalSince(notifications[index].fireDate)) >= 1
            {
                record.notifications[index].fireDate = date
            }
        }
        return record
    }

    /// The record at a later moment: what was due by then has come.
    func advanced(to now: Date) -> Self {
        var record = self
        let due = notifications.filter { $0.fireDate <= now }
        record.notifications.removeAll { $0.fireDate <= now }
        record.announced.formUnion(due.flatMap(\.marks))
        // A session is long over after a week, and its time will not change any more.
        record.announced = record.announced.filter { $0.start > now.addingTimeInterval(-7 * 24 * 3600) }
        return record
    }
}

/// Everything that should be pending at one moment.
public struct ReminderPlan: Equatable, Sendable {
    /// iOS keeps this many for an app, and drops the others without a word.
    static let limit = 64
    /// iOS needs a moment to take a notification. One that is due sooner could be too late, and then never come.
    static let shortestNotice: TimeInterval = 5

    /// In the order they come, and never more than iOS keeps.
    public private(set) var notifications: [PlannedNotification] = []
    /// How many more there would be if iOS kept them.
    public private(set) var left = 0

    /// Decides what should be pending. It is the one place that does, and it changes nothing itself.
    ///
    /// - Parameters:
    ///   - season: the season to follow.
    ///   - settings: what the person chose.
    ///   - record: what was pending after the last plan. Its notifications that are due by now count as sent.
    ///   - canNotify: whether iOS lets the app send notifications.
    ///   - now: the moment to plan for.
    ///   - timeZone: where the person is. Their waking hours are on the clock there.
    public init(
        season: Season, settings: ReminderSettings, record: ReminderRecord, canNotify: Bool, now: Date,
        timeZone: TimeZone
    ) {
        let record = record.advanced(to: now)
        guard settings.notifies, canNotify else { return }
        let announced = Set(record.announced.compactMap { season.current($0) })
        for race in season.races where race.status != .cancelled {
            for session in race.sessions where settings.followed.contains(session.kind.group) {
                guard let start = session.time.start, start > now else { continue }
                let mark = SessionMark(session: season.reference(to: session.kind, of: race), start: start)
                guard !announced.contains(mark) else { continue }
                let id = "\(PlannedNotification.idPrefix)\(mark.session.id)"
                let planned = record.notifications.first { $0.id == id }?.fireDate
                let fireDate = Self.fireDate(
                    start: start, lead: settings.lead, planned: planned, now: now,
                    adjusted: { settings.wakingHours.firstAwake(from: $0, to: start, in: timeZone) })
                guard let fireDate else { continue }
                notifications.append(
                    PlannedNotification(
                        id: id, fireDate: fireDate, title: session.kind.title(start: start, at: fireDate),
                        body: race.status == .notConfirmed ? "\(race.name). Not confirmed." : race.name,
                        marks: [mark]))
            }
        }
        keepWhatFits()
    }

    /// When to ring for a session: the chosen time before it, or the next shorter choice if that has passed already.
    private static func fireDate(
        start: Date, lead: Int, planned: Date?, now: Date, adjusted: (Date) -> Date?
    ) -> Date? {
        for choice in [lead] + ReminderSettings.leads.filter({ $0 < lead }) {
            guard let date = adjusted(start.addingTimeInterval(-60 * Double(choice))) else { continue }
            // One that is already pending is left alone to the last second: if it moved now, it could come twice.
            if date > now.addingTimeInterval(shortestNotice) || (date > now && date == planned) { return date }
        }
        return nil
    }

    /// Keeps the next ones. The last one says that it is the last, because nothing else would: others may be left out,
    /// have no time yet, or be in a season that is not out yet.
    private mutating func keepWhatFits() {
        notifications.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        left = max(0, notifications.count - Self.limit)
        notifications.removeLast(left)
        guard !notifications.isEmpty else { return }
        notifications[notifications.count - 1].body +=
            left > 0
            ? "\nThis is the last one planned. Open the app to get more."
            : "\nThis is the last one planned for now. Open the app from time to time, so that it can plan more."
    }
}

extension Season {
    /// The mark under the name that the session's race has now, or nil if the race is gone.
    func current(_ mark: SessionMark) -> SessionMark? {
        race(of: mark.session).map { race in
            SessionMark(session: reference(to: mark.session.kind, of: race), start: mark.start)
        }
    }
}

extension WakingHours {
    /// The first moment in this span when someone is awake: its beginning, or the hour they get up.
    func firstAwake(from date: Date, to end: Date, in timeZone: TimeZone) -> Date? {
        if contains(date, in: timeZone) { return date }
        return nextStart(from: date, in: timeZone).flatMap { $0 <= end ? $0 : nil }
    }
}

extension SessionKind {
    /// "Race in 15 minutes". It says how long, not what time: that stays right in every time zone.
    func title(start: Date, at date: Date) -> String {
        let minutes = Int((start.timeIntervalSince(date) / 60).rounded())
        return switch minutes {
        case ...0: "\(name) starts now"
        case 1: "\(name) in 1 minute"
        case 60: "\(name) in 1 hour"
        default: "\(name) in \(minutes) minutes"
        }
    }
}
