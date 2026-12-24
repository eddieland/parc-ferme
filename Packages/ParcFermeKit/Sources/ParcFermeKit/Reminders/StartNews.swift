import Foundation

/// What the person knows about the start of one session, once the app has said it.
struct ToldStart: Hashable, Codable, Sendable {
    var session: SessionReference
    let state: StartState
    /// When the last move that this covers was noticed. Only later ones are news.
    let noticed: Date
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
    /// Compares what the calendar says now with what the person was told last. So a start that moved twice is told
    /// once, and one that is back before anybody heard of it is not told at all.
    mutating func addNews() {
        let moves = Dictionary(grouping: season.moves.filter { $0.isNews(at: now) }, by: \.session)
        var told = Dictionary(record.told.map { ($0.session, $0) }) { $0.noticed > $1.noticed ? $0 : $1 }
        for session in toldByAlarm {
            guard let last = moves[session]?.last, let state = season.startState(of: session) else { continue }
            told[session] = ToldStart(session: session, state: state, noticed: last.noticed)
        }
        // The moves themselves are forgotten after that time.
        plan.told = Set(told.values.filter { $0.noticed + StartMove.newsTime > now })

        let news = moves.compactMap { session, moves in self.news(of: session, moves, told: told[session]) }
        for item in news.sorted(by: { ($0.first, $0.id) < ($1.first, $1.id) }) {
            if let index = plan.news.firstIndex(where: { $0.id == item.id }) {
                plan.news[index].tells.formUnion(item.tells)
            } else {
                plan.news.append(item)
            }
        }
        let all = plan.news.reduce(into: Set()) { $0.formUnion($1.tells) }
        plan.shown = isOpen ? all : record.shown.intersection(all)
        addNewsNotification()
    }

    /// One for all of them. Whoever has seen the news in the app does not get it again.
    private mutating func addNewsNotification() {
        let unseen = plan.news.filter { !$0.tells.isSubset(of: plan.shown) }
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
                    ? unseen[0].text : unseen.map { "\($0.title). \($0.text)" }.joined(separator: "\n"), marks: [])
        }
        // One that is pending keeps its moment, or it would move on with every run.
        let pending = record.notifications.first { $0.kind == .news }.flatMap { old in
            let new = notification(at: min(old.fireDate, date))
            return new == old || new.fireDate > now.addingTimeInterval(ReminderPlan.shortestNotice) ? new : nil
        }
        plan.notifications.append(pending ?? notification(at: date))
        plan.announcing = unseen.reduce(into: Set()) { $0.formUnion($1.tells) }
    }

    /// Nil if there is nothing to say: the person knows it, does not follow the session, or it is too far away or over.
    private func news(of session: SessionReference, _ moves: [StartMove], told: ToldStart?) -> StartNews? {
        let fresh = moves.filter { move in told.map { move.noticed > $0.noticed } ?? true }
        guard settings.followed.contains(session.kind.group) || isWanted(session),
            let race = season.race(of: session), let new = season.startState(of: session),
            let old = told?.state ?? fresh.first?.from, let last = fresh.last, old != new,
            StartMove.isNear(old, new, at: now), let (title, text) = words(of: session.kind, race, from: old, to: new)
        else { return nil }
        return StartNews(
            title: title, text: text,
            tells: [ToldStart(session: session, state: new, noticed: last.noticed)],
            first: [old.date, new.date].compactMap(\.self).filter { $0 > now }.min() ?? .distantFuture)
    }

    private func words(
        of kind: SessionKind, _ race: Race, from old: StartState, to new: StartState
    ) -> (title: String, text: String)? {
        let name = String(localized: kind.name)
        switch new {
        case .cancelled:
            return ("\(race.name) is cancelled", "None of its sessions takes place.")
        case .dropped:
            return ("\(name) is off", "\(race.name): it is no longer part of the weekend.")
        case .timeUnknown(let day):
            let style = Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).month(.wide).day()
            let date = day.noon(in: timeZone).formatted(style)
            return ("\(name) has no time yet", "\(race.name): it is on \(date), but the time is not known yet.")
        case .at(let start):
            let time = start.nightText(in: timeZone, locale: locale)
            let instead = old.date.map { ", not \($0.oldText(beside: start, in: timeZone, locale: locale))" } ?? ""
            guard start > now else { return ("\(name) has started", "\(race.name): it started \(time)\(instead).") }
            let status = race.status == .notConfirmed ? " The race is not confirmed." : ""
            guard let date = old.date else {
                let isBack = [.cancelled, .dropped].contains(old)
                return (
                    isBack ? "\(name) takes place after all" : "\(name) has a time",
                    "\(race.name): it starts \(time).\(status)"
                )
            }
            guard let shift = start.shift(from: date, in: timeZone, locale: locale) else { return nil }
            return ("\(name) starts \(shift)", "\(race.name): it now starts \(time)\(instead).\(status)")
        }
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
