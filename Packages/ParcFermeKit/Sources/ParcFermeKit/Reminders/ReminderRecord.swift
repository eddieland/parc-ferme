import Foundation

/// A notification that should be pending.
public struct PlannedNotification: Hashable, Codable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case session
        /// Asks about one alarm, or about several for the same night.
        case offer, offers
        /// Says what the app did to an alarm.
        case change
        /// Says which starts have moved.
        case news
        /// Asks whether to set a reminder for a big race.
        case bigRaceSuggestion
    }

    /// What every ID begins with, so that the app's other notifications can be told apart.
    public static let idPrefix = "plan, "

    /// The same for as long as it is about the same thing, so that a new one replaces the old one.
    public let id: String
    public let kind: Kind
    public internal(set) var fireDate: Date
    public let title: String
    public internal(set) var body: String
    /// The sessions it is about.
    let marks: [SessionMark]
    /// What the person knows about starts once it has come.
    var tells: Set<ToldStart> = []
    /// A suggestion uses the device's clock, so that it stays in waking hours after a change of time zone.
    public internal(set) var localTime: DateComponents?

    /// The sessions it asks about.
    public var offered: [SessionReference] { marks.map(\.session) }

    static func id(of session: SessionReference) -> String { idPrefix + session.id }
}

extension PlannedNotification {
    /// Asks whether to set an alarm for each of these sessions, which are in the same night.
    public init(offer nights: [NightSession], id: String, at date: Date, in timeZone: TimeZone, locale: Locale) {
        let title =
            if let night = nights.first, nights.count == 1 {
                "Set an alarm for \(night.kind.inSentence)?"
            } else {
                "Set \(nights.count) alarms for tonight?"
            }
        let lines = nights.map { night in
            let ring = night.ringsAt.ringText(before: night.start, in: timeZone, locale: locale)
            // The title names the session if there is only one.
            let name = nights.count == 1 ? night.raceName : night.name
            return "\(name)\(night.isConfirmed ? "" : " (not confirmed)")\(night.isOwn ? " (your own time)" : ""): "
                + "\(night.start.nightText(in: timeZone, locale: locale)). The alarm would ring at \(ring)."
        }
        self.init(
            id: id, kind: nights.count == 1 ? .offer : .offers, fireDate: date, title: title,
            body: lines.joined(separator: "\n"),
            marks: nights.map { SessionMark(session: $0.session, start: $0.start) })
    }
}

/// What was pending after the last time the plan was applied, and what has been said since the beginning.
public struct ReminderRecord: Equatable, Codable, Sendable {
    public internal(set) var notifications: [PlannedNotification] = []
    public internal(set) var alarms: [SessionAlarm] = []
    /// The sessions that a notification has come for, with the start they had then.
    var announced: Set<SessionMark> = []
    /// The sessions that an alarm has rung for.
    var rang: Set<SessionMark> = []
    /// The sessions that an evening offer has asked about.
    var offered: Set<SessionMark> = []
    /// The big races whose question was due, even if their start moves afterwards.
    var suggestedBigRaces: Set<SessionReference> = []
    /// As in the plan.
    var changes: [AlarmChange] = []
    var suspended: Set<SessionReference> = []
    var told: Set<ToldStart> = []
    /// What iOS allowed when the app planned last. A widget cannot always find out.
    var access: ReminderAccess?
    /// When the calendar was fetched that the last plan is for. Nil if it was the one in the app.
    var planned: Date?

    public init() {
        // Nothing is pending yet.
    }

    /// Save the earliest time a question could come, before touching iOS, in case the app is ended while setting it.
    /// The next run goes by what is still pending. With none pending after that time, it does not ask again.
    mutating func expectSuggestions(in planned: [PlannedNotification]) {
        for suggestion in planned where suggestion.kind == .bigRaceSuggestion {
            if let index = notifications.firstIndex(where: { $0.id == suggestion.id }) {
                if suggestion.fireDate < notifications[index].fireDate { notifications[index] = suggestion }
            } else {
                notifications.append(suggestion)
            }
        }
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

    /// The record at a later moment: what was due by then has come. If iOS does not let the app notify, nobody has read
    /// in a notification what has changed, so that the app still has to say it.
    func advanced(to now: Date, canNotify: Bool) -> Self {
        var record = self
        var told: [SessionReference: ToldStart] = [:]
        // One from the future was noted while the clock was wrong, and would hide what comes after it.
        told.learn(self.told.filter { $0.noticed < now.addingTimeInterval(3600) }, isRead: false)
        for notification in notifications where notification.fireDate <= now {
            switch notification.kind {
            case .session: record.announced.formUnion(notification.marks)
            case .offer, .offers: record.offered.formUnion(notification.marks)
            case .bigRaceSuggestion: record.suggestedBigRaces.formUnion(notification.offered)
            case .news, .change:
                guard canNotify else { continue }
                told.learn(notification.tells, isRead: true)
                for index in changes.indices where changes[index].notificationID == notification.id {
                    record.changes[index].notifiesAt = nil
                }
            }
        }
        for alarm in alarms where alarm.fireDate <= now {
            // It has rung for this start, so that is the one they know. What follows is news.
            for change in record.changes where change.session == alarm.session && change.event != .removed {
                told.learn(change.tells.filter { $0.state == .at(alarm.start) }, isRead: true)
            }
            record.changes.removeAll { $0.session == alarm.session && $0.event != .removed }
        }
        record.told = Set(told.values)
        record.notifications.removeAll { $0.fireDate <= now }
        record.rang.formUnion(alarms.filter { $0.fireDate <= now }.map(\.mark))
        record.alarms.removeAll { $0.fireDate <= now }
        // A session is long over after a week, and its time will not change any more.
        let old = now.addingTimeInterval(-7 * 24 * 3600)
        record.announced = record.announced.filter { $0.start > old }
        record.rang = record.rang.filter { $0.start > old }
        record.offered = record.offered.filter { $0.start > old }
        return record
    }

    /// The person has read this in the app, and has said yes to an alarm for these starts.
    mutating func read(news: [StartNews], changes read: [AlarmChange], accepted: [SeenStart] = []) {
        var known: [SessionReference: ToldStart] = [:]
        known.learn(told, isRead: false)
        for tells in news.map(\.tells) + read.map(\.tells) { known.learn(tells, isRead: true) }
        // A card about that very start stays until its OK.
        for seen in accepted where known[seen.session]?.state != .at(seen.start) {
            known.learn(
                [ToldStart(session: seen.session, state: .at(seen.start), noticed: seen.seen)], isRead: true)
        }
        told = Set(known.values)
        changes.removeAll { change in read.contains(where: change.isSame) }
    }

    /// The record with each race under the name it has now. A race that is gone keeps its old one.
    func renamed(for season: Season) -> Self {
        func current(_ marks: Set<SessionMark>) -> Set<SessionMark> {
            Set(marks.map { SessionMark(session: season.current($0.session) ?? $0.session, start: $0.start) })
        }
        var record = self
        record.announced = current(announced)
        record.rang = current(rang)
        record.offered = current(offered)
        record.suspended = Set(suspended.map { season.current($0) ?? $0 })
        record.told = Set(
            told.map { told in
                var told = told
                told.session = season.current(told.session) ?? told.session
                return told
            })
        for index in changes.indices {
            let session = changes[index].session
            record.changes[index].session = season.current(session) ?? session
        }
        record.alarms = alarms.map { alarm in
            SessionAlarm(
                session: season.current(alarm.session) ?? alarm.session, raceName: alarm.raceName, kind: alarm.kind,
                isConfirmed: alarm.isConfirmed, isOwn: alarm.isOwn, start: alarm.start, fireDate: alarm.fireDate)
        }
        return record
    }
}

extension PlannedNotification {
    /// The first version of the app had only notifications for sessions, and did not save the kind.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        kind = try values.decodeIfPresent(Kind.self, forKey: .kind) ?? .session
        fireDate = try values.decode(Date.self, forKey: .fireDate)
        title = try values.decode(String.self, forKey: .title)
        body = try values.decode(String.self, forKey: .body)
        marks = try values.decode([SessionMark].self, forKey: .marks)
        tells = try values.decodeIfPresent(Set<ToldStart>.self, forKey: .tells) ?? []
        localTime = try values.decodeIfPresent(DateComponents.self, forKey: .localTime)
    }
}

extension ReminderRecord {
    /// Takes nothing for whatever an older version of the app did not save.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        notifications = try values.decode([PlannedNotification].self, forKey: .notifications)
        announced = try values.decode(Set<SessionMark>.self, forKey: .announced)
        alarms = try values.decodeIfPresent([SessionAlarm].self, forKey: .alarms) ?? []
        rang = try values.decodeIfPresent(Set<SessionMark>.self, forKey: .rang) ?? []
        offered = try values.decodeIfPresent(Set<SessionMark>.self, forKey: .offered) ?? []
        suggestedBigRaces = try values.decodeIfPresent(Set<SessionReference>.self, forKey: .suggestedBigRaces) ?? []
        changes = try values.decodeIfPresent([AlarmChange].self, forKey: .changes) ?? []
        suspended = try values.decodeIfPresent(Set<SessionReference>.self, forKey: .suspended) ?? []
        told = try values.decodeIfPresent(Set<ToldStart>.self, forKey: .told) ?? []
        if !values.contains(.told) {
            // That version did not note that the notification of a change had come.
            for index in changes.indices
            where !notifications.contains(where: { $0.id == changes[index].notificationID }) {
                changes[index].notifiesAt = nil
            }
        }
        access = try values.decodeIfPresent(ReminderAccess.self, forKey: .access)
        planned = try values.decodeIfPresent(Date.self, forKey: .planned)
    }
}
