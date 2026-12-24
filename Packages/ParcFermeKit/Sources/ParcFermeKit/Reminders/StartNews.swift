import Foundation

/// What the person knows about the start of one session, because the app has shown it or a notification has come.
struct ToldStart: Hashable, Codable, Sendable {
    var session: SessionReference
    let state: StartState
    /// When the last move that this covers was noticed. Only later ones are news.
    let noticed: Date
    /// What they knew before that. The app shows the news until they have read it, and then this is nil.
    var before: StartState?
}

extension [SessionReference: ToldStart] {
    /// Remembers what the person knows from now on, unless they know something later already.
    mutating func learn(_ starts: Set<ToldStart>, isRead: Bool) {
        for var start in starts where self[start.session].map({ $0.noticed <= start.noticed }) ?? true {
            if isRead { start.before = nil }
            self[start.session] = start
        }
    }
}

/// A start that was on the screen when the person said yes to its alarm. That is the one they count on from then on,
/// also if the app has never said that it had moved, because it was too far away.
public struct SeenStart: Equatable, Sendable {
    let session: SessionReference
    let start: Date
    /// When the calendar with it was fetched. A move that was noticed later is still news.
    let seen: Date
}

extension ReminderPlan {
    /// The starts of these sessions as the app shows them with this plan. Not those that the person has set: they are
    /// known anyway, and go when the person takes them back.
    public func startsSeen(of sessions: [SessionReference]) -> [SeenStart] {
        let starts =
            (alarms + unset).filter { !$0.isOwn }.map { ($0.session, $0.start) }
            + nights.filter { !$0.isOwn }.map { ($0.session, $0.start) }
        return sessions.compactMap { session in
            starts.first { $0.0 == session }.map { SeenStart(session: session, start: $0.1, seen: fetched) }
        }
    }
}

/// A start that has moved, for the app to say once.
public struct StartNews: Hashable, Sendable, Identifiable {
    /// "Race starts 1 hour, 30 minutes earlier"
    public let title: String
    /// "Example Grand Prix: it now starts Sunday, March 10, at 1:30 PM, not at 3:00 PM."
    public let text: String
    /// What the person knows after reading it. A cancelled race is one piece of news for all its sessions.
    var tells: Set<ToldStart>
    /// The first moment that it is about and that is still to come.
    var first: Date

    public var id: String { "\(title), \(text)" }
}

/// What there is to say about starts that have moved.
extension ReminderPlanner {
    /// Compares what the calendar says now with what the person knows. So a start that moved twice is told once, and
    /// one that is back before anybody heard of it is not told at all.
    mutating func addNews() {
        for session in Set(season.moves.map(\.session)) {
            guard let item = news(of: session) else { continue }
            if let index = plan.news.firstIndex(where: { $0.id == item.id }) {
                plan.news[index].tells.formUnion(item.tells)
                plan.news[index].first = min(plan.news[index].first, item.first)
            } else {
                plan.news.append(item)
            }
        }
        plan.news.sort { ($0.first, $0.id) < ($1.first, $1.id) }
        if isOpen {
            for item in plan.news { told.learn(item.tells, isRead: false) }
        }
        addNewsNotification()
        // The moves themselves are forgotten after that time.
        plan.told = Set(told.values.filter { $0.noticed + StartMove.newsTime > now })
    }

    /// One for all of them. Whoever has seen the news in the app does not get it again.
    private mutating func addNewsNotification() {
        let unseen = plan.news.filter { item in !item.tells.allSatisfy { told[$0.session]?.state == $0.state } }
        guard settings.notifies, access.canNotify, let first = unseen.map(\.first).min() else { return }
        let soon = now.addingTimeInterval(2 * ReminderPlan.shortestNotice)
        // It can wait until the person gets up, unless they would miss something then.
        let awake = hours.firstAwake(from: soon, in: timeZone)
        let date = awake.flatMap { $0 < first.addingTimeInterval(-60 * Double(settings.lead)) ? $0 : nil } ?? soon
        func notification(at date: Date) -> PlannedNotification {
            PlannedNotification(
                id: "\(PlannedNotification.idPrefix)news", kind: .news, fireDate: date,
                title: unseen.count == 1 ? unseen[0].title : "\(unseen.count) changes to the schedule",
                body: unseen.count == 1
                    ? unseen[0].text : unseen.map { "\($0.title). \($0.text)" }.joined(separator: "\n"),
                marks: [], tells: unseen.reduce(into: Set()) { $0.formUnion($1.tells) })
        }
        // One that is pending keeps its moment, or it would move on with every run. Not if the person sleeps then,
        // because they are somewhere else by now.
        let pending = record.notifications.first { $0.kind == .news }.flatMap { old -> PlannedNotification? in
            guard old.fireDate < date, date == soon || hours.contains(old.fireDate, in: timeZone) else { return nil }
            let new = notification(at: old.fireDate)
            return new == old || new.fireDate > now.addingTimeInterval(ReminderPlan.shortestNotice) ? new : nil
        }
        plan.notifications.append(pending ?? notification(at: date))
    }

    /// Nil if there is nothing to say: the person knows it, hears it with their alarm, does not follow the session, or
    /// it is too far away or over.
    private func news(of session: SessionReference) -> StartNews? {
        guard settings.followed.contains(session.kind.group) || isWanted(session), !toldByAlarm.contains(session),
            let race = season.race(of: session), let new = season.startState(of: session),
            let old = known(session), StartMove.isNear(old, new, at: now),
            let (title, text) = words(of: session.kind, race, from: old, to: new)
        else { return nil }
        // What has started already cannot wait.
        let hasStarted = new.date.map { $0 <= now } ?? false
        let isOver = new != .cancelled && hasLostOwnStart(session, at: old.date)
        return StartNews(
            title: title, text: text + (isOver ? " Your own time has ended." : ""), tells: starts(toldWith: session),
            first: hasStarted
                ? now : [old.date, new.date].compactMap(\.self).filter { $0 > now }.min() ?? .distantFuture)
    }

    /// The start that the person has set, as long as they have not heard that it has ended.
    func countedOwnStart(_ session: SessionReference) -> Date? {
        guard let own = season.ownStarts[session] else { return nil }
        let knowsBetter = !season.hasOwnStart(session) && told[session].map { $0.noticed > own.seen } ?? false
        return knowsBetter ? nil : own.start
    }

    /// Whether this start was the person's own, and the source has published another one since.
    func hasLostOwnStart(_ session: SessionReference, at start: Date?) -> Bool {
        season.ownStarts[session].map { $0.start == start } ?? false && !season.hasOwnStart(session)
    }

    /// What the person thinks of a session whose start is another one now, or what they thought until the app showed
    /// them. Nil if there is no news for them.
    private func known(_ session: SessionReference) -> StartState? {
        let moves = season.moves.filter { $0.session == session && $0.isNews(at: now) }
        guard let last = moves.last, let new = season.startState(of: session) else { return nil }
        if let own = countedOwnStart(session) { return new == .at(own) ? nil : .at(own) }
        guard let told = told[session] else { return moves.first.flatMap { $0.from == new ? nil : $0.from } }
        if told.state == new { return told.before == new ? nil : told.before }
        return last.noticed > told.noticed ? told.state : nil
    }

    /// What the person knows once they have heard about this session. That a race is cancelled counts for all of its
    /// sessions, also for those that are too far away or that they do not follow yet.
    func starts(toldWith session: SessionReference) -> Set<ToldStart> {
        guard let race = season.race(of: session) else { return [] }
        let kinds = race.status == .cancelled ? race.sessions.map(\.kind) : [session.kind]
        let starts = kinds.compactMap { kind -> ToldStart? in
            let session = season.reference(to: kind, of: race)
            return season.moves.last { $0.session == session }.map { last in
                ToldStart(
                    session: session, state: StartState(of: kind, in: race), noticed: last.noticed,
                    before: known(session))
            }
        }
        return Set(starts)
    }

    private func words(
        of kind: SessionKind, _ race: Race, from old: StartState, to new: StartState
    ) -> (title: String, text: String)? {
        let name = String(localized: kind.name)
        let instead = instead(of: old, now: new, in: race.timeZone ?? .gmt)
        switch new {
        case .cancelled:
            return ("\(race.name) is cancelled", "None of its sessions still to come takes place.")
        case .dropped:
            return ("\(name) is off", "\(race.name): it is no longer part of the weekend.")
        case .timeUnknown(let day):
            return (
                "\(name) has no time yet", "\(race.name): it is on \(text(day))\(instead). The time is not known yet."
            )
        case .at(let start):
            let time = start.nightText(in: timeZone, locale: locale)
            guard start > now else { return ("\(name) has started", "\(race.name): it started \(time)\(instead).") }
            let status = race.status == .notConfirmed ? " The race is not confirmed." : ""
            guard let date = old.date else {
                let isBack = [.cancelled, .dropped].contains(old)
                return (
                    isBack ? "\(name) takes place after all" : "\(name) has a time",
                    "\(race.name): it starts \(time)\(instead).\(status)"
                )
            }
            guard let shift = start.shift(from: date, in: timeZone, locale: locale) else { return nil }
            return ("\(name) starts \(shift)", "\(race.name): it now starts \(time)\(instead).\(status)")
        }
    }

    /// The old start with a "not", or nothing if only its time has become known or unknown. A day without a time is
    /// the one at the venue.
    private func instead(of old: StartState, now new: StartState, in venue: TimeZone) -> String {
        switch (old, new) {
        case (.at(let old), .at(let new)): ", not \(old.oldText(beside: new, in: timeZone, locale: locale))"
        case (.at(let old), .timeUnknown(let day)) where Day(old, in: venue) != day:
            ", not \(old.nightText(in: timeZone, locale: locale))"
        case (.timeUnknown(let day), .at(let new)) where Day(new, in: venue) != day: ", not \(text(day))"
        case (.timeUnknown(let day), .timeUnknown): ", not \(text(day))"
        default: ""
        }
    }

    /// "Sunday, March 10"
    private func text(_ day: Day) -> String {
        day.noon(in: timeZone)
            .formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).month(.wide).day())
    }
}

extension Date {
    /// By how much this start differs from an old one, such as "1 hour, 30 minutes later". Nil if it is no minute.
    func shift(from old: Date, in timeZone: TimeZone, locale: Locale) -> String? {
        // On the clock, so that the same time tomorrow is one day later also when the clocks change.
        let parts = Calendar.gregorian(in: timeZone)
            .dateComponents([.day, .hour, .minute], from: min(self, old), to: max(self, old))
        let minutes = ((parts.day ?? 0) * 24 + (parts.hour ?? 0)) * 60 + (parts.minute ?? 0)
        guard minutes > 0 else { return nil }
        let amount = Duration.seconds(60 * minutes)
            .formatted(.units(allowed: [.days, .hours, .minutes], width: .wide).locale(locale))
        return "\(amount) \(self > old ? "later" : "earlier")"
    }

    /// An old start, with its day if that is another one: "at 3:00 PM".
    fileprivate func oldText(beside new: Date, in timeZone: TimeZone, locale: Locale) -> String {
        guard Day(self, in: timeZone) == Day(new, in: timeZone) else { return nightText(in: timeZone, locale: locale) }
        return "at \(formatted(FormatStyle(locale: locale, timeZone: timeZone).hour().minute()))"
    }
}
