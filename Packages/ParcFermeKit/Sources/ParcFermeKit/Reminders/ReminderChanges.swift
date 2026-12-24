import Foundation

/// What the app did to alarms by itself, and how it says so.
extension ReminderPlanner {
    /// Compares the alarms with those that were set before, and says what is different without the person's doing.
    mutating func addChanges() {
        var changes = record.changes.filter { $0.expires > now && !isTurnedOff($0.session) }.compactMap(updated)
        plan.suspended = record.suspended.filter { reference in
            isWanted(reference) && !plan.alarms.contains { $0.session == reference }
        }
        for old in record.alarms {
            guard let change = change(of: old) else { continue }
            changes.removeAll { $0.id == change.id }
            changes.insert(change, at: 0)
            if !plan.alarms.contains(where: { $0.session == old.session }) { plan.suspended.insert(old.session) }
        }
        for alarm in plan.alarms where record.suspended.contains(alarm.session) {
            changes.removeAll { $0.id == alarm.session.id }
            changes.insert(change(.setAgain, of: alarm), at: 0)
        }
        // A change that the person removed the alarm for themselves is settled.
        changes.removeAll { change in !isWanted(change.session) && race(of: change.session) != nil }
        for index in changes.indices {
            guard let date = changes[index].notifiesAt, date > now else { continue }
            if isOpen {
                changes[index].notifiesAt = nil
            } else if access.canNotify {
                let change = changes[index]
                plan.notifications.append(
                    PlannedNotification(
                        id: "\(PlannedNotification.idPrefix)change, \(change.id)", kind: .change, fireDate: date,
                        title: change.title, body: change.text, marks: []))
            }
        }
        plan.changes = changes
    }

    /// An earlier change as it has to be told now, or nil if it is not true any more.
    private func updated(_ change: AlarmChange) -> AlarmChange? {
        var change = change
        if let alarm = plan.alarms.first(where: { $0.session == change.session }) {
            if change.event == .removed || change.event == .notConfirmed && alarm.isConfirmed { return nil }
            change.name = alarm.name
            change.text = text(for: change.event, alarm)
        } else if change.event == .removed, let (reason, text) = removal(of: change.session, name: change.name) {
            // Another reason is news: what the person was told is not true any more.
            guard reason == change.reason else {
                return self.change(
                    .removed, of: change.session, name: change.name, text: text, until: change.expires,
                    reason: reason)
            }
            change.text = text
        }
        // The person may sleep at other hours by now, or be somewhere else.
        change.notifiesAt = change.notifiesAt.flatMap { [hours, timeZone] date in
            date > now ? hours.firstAwake(from: date, in: timeZone) : date
        }
        return change
    }

    /// Whether the person still has a yes for this session, given for itself or for all of its kind.
    private func isWanted(_ reference: SessionReference) -> Bool {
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
        guard !isTurnedOff(old.session) else { return nil }
        if let new = plan.alarms.first(where: { $0.session == old.session }) {
            let event: AlarmChange.Event
            if new.start != old.start {
                event = .moved
            } else if old.isConfirmed, !new.isConfirmed {
                event = .notConfirmed
            } else {
                return nil
            }
            return change(event, of: new)
        }
        // While a race is gone, no season can say whether the person removed the alarm. A big race keeps its name.
        guard isWanted(old.session) || (race(of: old.session) == nil && !old.session.isBigRace) else { return nil }
        let (reason, text) = removal(of: old.session, name: old.name) ?? (nil, missedRemoval(of: old))
        // Long enough for someone who gets no notifications and does not open the app every day.
        return change(
            .removed, of: old.session, name: old.name, text: text,
            until: old.start.addingTimeInterval(7 * 24 * 3600), reason: reason)
    }

    private func change(_ event: AlarmChange.Event, of alarm: SessionAlarm) -> AlarmChange {
        change(event, of: alarm.session, name: alarm.name, text: text(for: event, alarm), until: alarm.start)
    }

    private func change(
        _ event: AlarmChange.Event, of session: SessionReference, name: String, text: String,
        until expires: Date, reason: AlarmChange.Reason? = nil
    ) -> AlarmChange {
        // Not at once if the person sleeps: the change can wait until they get up.
        let soon = now.addingTimeInterval(2 * ReminderPlan.shortestNotice)
        let awake = hours.firstAwake(from: soon, in: timeZone)
        return AlarmChange(
            session: session, event: event, reason: reason, name: name, text: text, notifiesAt: isOpen ? nil : awake,
            expires: max(expires, (awake ?? soon).addingTimeInterval(24 * 3600)))
    }

    private func text(for event: AlarmChange.Event, _ alarm: SessionAlarm) -> String {
        if event == .notConfirmed {
            return "\(alarm.name): The race is not in the latest calendar, but it is not cancelled either. "
                + "The alarm stays."
        }
        let ring = alarm.fireDate.ringText(before: alarm.start, in: timeZone, locale: locale)
        return "\(alarm.name): it starts \(alarm.start.nightText(in: timeZone, locale: locale)). "
            + "The alarm rings at \(ring).\(alarm.isConfirmed ? "" : " The race is not confirmed.")"
    }

    /// Why a session has no alarm although it has a yes, or nil if it is only too late for one.
    private func removal(of reference: SessionReference, name: String) -> (AlarmChange.Reason, String)? {
        func because(_ reason: AlarmChange.Reason, _ text: String) -> (AlarmChange.Reason, String) {
            (reason, "\(name): \(text)")
        }
        guard let race = race(of: reference) else {
            return because(.gone, "the race is no longer in the calendar.")
        }
        if race.status == .cancelled { return because(.cancelled, "the race is cancelled.") }
        guard let session = race.sessions.first(where: { $0.kind == reference.kind }) else {
            return because(.dropped, "it is no longer part of the weekend.")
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
        return because(
            .byDay, "it now starts while you are awake\(isNotified ? ", so you get a notification instead" : "").")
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
