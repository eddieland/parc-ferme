import Foundation

/// What the app did to alarms by itself, and how it says so.
extension ReminderPlanner {
    /// Compares the alarms with those that were set before, and says what is different without the person's doing.
    mutating func addChanges() {
        var changes = earlierChanges()
        plan.suspended = record.suspended.filter { reference in
            isWanted(reference) && !plan.alarms.contains { $0.session == reference }
        }
        for old in record.alarms { compare(old, &changes) }
        for alarm in plan.alarms where record.suspended.contains(alarm.session) {
            changes.removeAll { $0.id == alarm.session.id }
            if let change = changeBack(to: alarm) { changes.insert(change, at: 0) }
        }
        // A change that the person removed the alarm for themselves is settled.
        changes.removeAll { change in !isWanted(change.session) && race(of: change.session) != nil }
        plan.changes = changes.filter { plan.shared[$0.session] == nil }.map { tell($0) }
    }

    /// Shows a change that nobody has heard of yet, or plans the notification that says it.
    private mutating func tell(_ change: AlarmChange) -> AlarmChange {
        guard let planned = change.notifiesAt else { return change }
        var change = change
        // It says what has moved too, so that needs no other word.
        let starts = change.tellsStart ? starts(toldWith: change.session) : []
        change.tells = starts
        if isOpen {
            told.learn(starts, isRead: true)
            change.notifiesAt = nil
            return change
        }
        toldByAlarm.formUnion(starts.map(\.session))
        // If its moment has passed, no notification has come: iOS did not take it, or the app may not send any.
        let date = planned > now ? planned : moment(isUrgent: isUrgent(change.session, change.event, change.reason))
        change.notifiesAt = date
        // While the person sleeps, the alarm itself is the word. After the start it would come too late.
        let isTooLate = plan.alarms.contains { $0.session == change.session && $0.start <= date }
        if access.canNotify, !isTooLate {
            plan.notifications.append(
                PlannedNotification(
                    id: change.notificationID, kind: .change, fireDate: date, title: change.title, body: change.text,
                    marks: [], tells: starts))
        }
        return change
    }

    /// Whether waiting for the morning is too long: there is no alarm, and the session has started or is about to. Or
    /// its race is cancelled, and another session would start before that.
    private func isUrgent(
        _ session: SessionReference, _ event: AlarmChange.Event, _ reason: AlarmChange.Reason?
    ) -> Bool {
        guard event == .removed else { return false }
        guard reason == .cancelled, let race = season.race(of: session) else { return reason == nil }
        let morning = moment(isUrgent: false)
        return race.sessions.contains { session in
            let reference = season.reference(to: session.kind, of: race)
            guard settings.followed.contains(session.kind.group) || isWanted(reference), let start = session.time.start
            else { return false }
            return start > now && start < morning
        }
    }

    /// The start that the person counts on: the last one that they have heard of. Without one it is that before the
    /// first move of the last days, or else this one.
    private func believed(_ session: SessionReference, else start: Date?) -> Date? {
        if let own = countedOwnStart(session) { return own }
        if let told = told[session] { return told.state.date }
        guard let first = season.moves.first(where: { $0.session == session && $0.isNews(at: now) }) else {
            return start
        }
        return first.from.date
    }

    /// The same for a session with an alarm. Whoever has gone back from their own start knows the official one.
    private func believed(of alarm: SessionAlarm) -> Date? {
        let isUndone = alarm.isOwn && season.ownStarts[alarm.session] == nil
        return believed(
            alarm.session, else: isUndone ? season.startState(of: alarm.session)?.date : alarm.start)
    }

    /// When to say something. Not at once if the person sleeps, unless it cannot wait until they get up.
    private func moment(isUrgent: Bool) -> Date {
        let soon = now.addingTimeInterval(2 * ReminderPlan.shortestNotice)
        return isUrgent ? soon : hours.firstAwake(from: soon, in: timeZone) ?? soon
    }

    /// The changes that the person has not dismissed yet, as they have to be told now.
    private mutating func earlierChanges() -> [AlarmChange] {
        var changes: [AlarmChange] = []
        for old in record.changes where old.expires > now && !isTurnedOff(old.session) {
            guard let change = updated(old) else { continue }
            changes.append(change)
        }
        return changes
    }

    /// Adds what has happened to an alarm since the last plan.
    private mutating func compare(_ old: SessionAlarm, _ changes: inout [AlarmChange]) {
        guard let change = change(of: old) else { return }
        let new = plan.alarms.first { $0.session == old.session }
        let known = believed(of: old)
        let last = record.changes.first { $0.id == old.session.id }
        // The app set this alarm by itself for a start that nobody has heard of. The news of the start is enough.
        if last == nil, known != old.start, new != nil || startState(of: old.session)?.date == known { return }
        changes.removeAll { $0.id == change.id }
        if new == nil, last?.event == .setAgain, last?.notifiesAt != nil, known != old.start,
            startState(of: old.session)?.date == known
        {
            // It was set again meanwhile, which nobody has heard either.
            plan.suspended.insert(old.session)
            return
        }
        if new == nil { plan.suspended.insert(old.session) }
        // It is back before anyone has heard that it had moved.
        if change.event == .moved, change.oldStart == new?.start { return }
        changes.insert(change, at: 0)
    }

    /// An alarm that was gone is set again. If nobody has heard that it was gone, it has only moved, or nothing has
    /// happened at all.
    private func changeBack(to alarm: SessionAlarm) -> AlarmChange? {
        guard let removal = record.changes.first(where: { $0.id == alarm.session.id && $0.event == .removed }),
            removal.notifiesAt != nil
        else { return change(.setAgain, of: alarm, oldStart: believed(alarm.session, else: nil)) }
        let known = believed(alarm.session, else: removal.oldStart)
        return known == alarm.start ? nil : change(.moved, of: alarm, oldStart: known)
    }

    /// An earlier change as it has to be told now, or nil if it is not true any more.
    private func updated(_ change: AlarmChange) -> AlarmChange? {
        var change = change
        let known = believed(change.session, else: change.oldStart)
        if change.notifiesAt != nil, change.event != .notConfirmed { change.oldStart = known }
        if let alarm = plan.alarms.first(where: { $0.session == change.session }) {
            // The person has set another start since, and knows that better than the app.
            if alarm.isOwn, change.event == .moved { return nil }
            if change.event == .removed || change.event == .notConfirmed && alarm.isConfirmed { return nil }
            change.name = alarm.name
            change.text = text(for: change.event, alarm, oldStart: change.oldStart)
        } else if change.event == .removed {
            if let (reason, text) = removal(of: change.session, name: change.name, oldStart: change.oldStart),
                reason == change.reason
            {
                change.text = text
            } else if let (reason, text) = removal(of: change.session, name: change.name, oldStart: known) {
                // Another reason is news: what the person was told is not true any more.
                return self.change(
                    .removed, of: change.session, name: change.name, text: text, until: change.expires,
                    reason: reason, oldStart: known)
            } else if let start = startState(of: change.session)?.date, start <= now,
                change.tells.contains(where: { $0.session == change.session && $0.state != .at(start) })
            {
                // It has started, and not when the person was to hear. If they have heard that, the news corrects it.
                guard change.notifiesAt != nil else { return nil }
                let time = start.nightText(in: timeZone, locale: locale)
                return self.change(
                    .removed, of: change.session, name: change.name,
                    text: "\(change.name): it started \(time), without its alarm.", until: change.expires,
                    oldStart: known)
            }
        } else {
            // The alarm has rung.
            return nil
        }
        // The person may sleep at other hours by now, or be somewhere else.
        if let date = change.notifiesAt, date > now, !isUrgent(change.session, change.event, change.reason) {
            change.notifiesAt = hours.firstAwake(from: date, in: timeZone) ?? date
        }
        return change
    }

    /// Whether the person still has a yes for this session, given for itself or for all of its kind.
    func isWanted(_ reference: SessionReference) -> Bool {
        // No rule for the season counts for a big race.
        if reference.isBigRace { return settings.answers.last { $0.session == reference }?.isYes == true }
        // While its race is gone, no season can say under which name the answer was given.
        let answer =
            race(of: reference) == nil
            ? settings.answers.last { $0.session.isLike(reference) }
            : season.answer(for: reference, in: settings.answers)
        if let answer { return answer.isYes }
        return settings.followed.contains(reference.kind.group)
            && settings.rules.contains { $0.year == reference.year && $0.group == reference.kind.group }
    }

    private func change(of old: SessionAlarm) -> AlarmChange? {
        guard !isTurnedOff(old.session), plan.shared[old.session] == nil else { return nil }
        let untold = record.changes.first { change in
            change.id == old.session.id && change.notifiesAt != nil && [.moved, .setAgain].contains(change.event)
        }
        let known = untold.map { believed(old.session, else: $0.oldStart) } ?? believed(of: old)
        if let new = plan.alarms.first(where: { $0.session == old.session }) {
            let event: AlarmChange.Event
            if new.start != old.start {
                event = untold?.event ?? .moved
            } else if old.isConfirmed, !new.isConfirmed {
                event = .notConfirmed
            } else {
                return nil
            }
            return change(event, of: new, oldStart: event == .notConfirmed ? nil : known)
        }
        // While a race is gone, no season can say whether the person removed the alarm. A big race keeps its name.
        guard isWanted(old.session) || (race(of: old.session) == nil && !old.session.isBigRace) else { return nil }
        let (reason, text) =
            removal(of: old.session, name: old.name, oldStart: known) ?? (nil, missedRemoval(of: old))
        // Long enough for someone who gets no notifications and does not open the app every day.
        return change(
            .removed, of: old.session, name: old.name, text: text,
            until: old.start.addingTimeInterval(7 * 24 * 3600), reason: reason, oldStart: known)
    }

    private func change(
        _ event: AlarmChange.Event, of alarm: SessionAlarm, oldStart: Date? = nil
    ) -> AlarmChange {
        change(
            event, of: alarm.session, name: alarm.name, text: text(for: event, alarm, oldStart: oldStart),
            until: alarm.start, oldStart: oldStart)
    }

    private func change(
        _ event: AlarmChange.Event, of session: SessionReference, name: String, text: String,
        until expires: Date, reason: AlarmChange.Reason? = nil, oldStart: Date? = nil
    ) -> AlarmChange {
        let moment = moment(isUrgent: isUrgent(session, event, reason))
        return AlarmChange(
            session: session, event: event, reason: reason, oldStart: oldStart, name: name, text: text,
            notifiesAt: moment, expires: max(expires, moment.addingTimeInterval(24 * 3600)))
    }

    private func text(for event: AlarmChange.Event, _ alarm: SessionAlarm, oldStart: Date?) -> String {
        if event == .notConfirmed {
            return "\(alarm.name): The race is not in the latest calendar, but it is not cancelled either. "
                + "The alarm stays."
        }
        if alarm.session.keyTime != nil {
            return "\(alarm.name): the alarm now rings \(alarm.fireDate.nightText(in: timeZone, locale: locale))."
        }
        let ring = alarm.fireDate.ringText(before: alarm.start, in: timeZone, locale: locale)
        let shift = oldStart.flatMap { alarm.start.shift(from: $0, in: timeZone, locale: locale) }
        return "\(alarm.name): it \(shift.map { "now starts \($0)," } ?? "starts") "
            + "\(alarm.start.nightText(in: timeZone, locale: locale)). \(alarm.isOwn ? "Your own time. " : "")"
            + "The alarm rings at \(ring).\(alarm.isConfirmed ? "" : " The race is not confirmed.")"
            + (hasLostOwnStart(alarm.session, at: oldStart) ? " Your own time has ended." : "")
    }

    /// Why a session has no alarm although it has a yes, or nil if it is only too late for one.
    private func removal(
        of reference: SessionReference, name: String, oldStart: Date?
    ) -> (AlarmChange.Reason, String)? {
        func because(_ reason: AlarmChange.Reason, _ text: String) -> (AlarmChange.Reason, String) {
            (reason, "\(name): \(text)")
        }
        guard let race = race(of: reference) else {
            return because(.gone, "the race is no longer in the calendar.")
        }
        if race.status == .cancelled { return because(.cancelled, "the race is cancelled.") }
        guard let session = race.sessions.first(where: { $0.kind == reference.kind }) else {
            return because(
                .dropped, reference.keyTime == nil ? "it is no longer part of the weekend." : "this key time is gone.")
        }
        guard let start = session.time.start else {
            return because(.timeUnknown, "its time is not known any more. The alarm comes back when it is.")
        }
        guard start > now else { return nil }
        if plan.unset.contains(where: { $0.session == reference }) {
            return because(
                .refused, access.canSetAlarms ? "iOS did not take it." : "alarms are off for this app in iOS Settings.")
        }
        // One for a big race rings by day too.
        guard !record.rang.contains(SessionMark(session: reference, start: start)), !reference.isBigRace,
            hours.contains(start, in: timeZone)
        else { return nil }
        let isNotified = plan.notifications.contains { $0.id == PlannedNotification.id(of: reference) }
        let time = start.nightText(in: timeZone, locale: locale)
        let instead = isNotified ? ", so you get a notification instead" : ""
        let shift = oldStart.flatMap { start.shift(from: $0, in: timeZone, locale: locale) }
        return because(
            .byDay,
            "it now starts \(shift.map { "\($0), " } ?? "")\(time), while you are awake\(instead)."
                + (session.own == nil ? "" : " Your own time.")
                + (hasLostOwnStart(reference, at: oldStart) ? " Your own time has ended." : ""))
    }

    /// What to say of an alarm that is gone because it is too late for it.
    private func missedRemoval(of old: SessionAlarm) -> String {
        guard let start = race(of: old.session)?.sessions.first(where: { $0.kind == old.kind })?.time.start,
            start > now
        else { return "\(old.name): it was moved to an earlier time and has started." }
        return record.rang.contains(SessionMark(session: old.session, start: start))
            ? "\(old.name): it is back at a time that the alarm has rung for already."
            : "\(old.name): it is about to start."
    }
}
