import Foundation

/// What someone asked for before a big race. Nothing comes for one without it.
public enum BigRaceReminder: Hashable, Sendable {
    case off, notification, alarm
}

extension BigRace {
    /// The race as the reminders know it. The rest of the app never sees it among the Grands Prix.
    var reference: SessionReference {
        SessionReference(
            year: day.year, race: name, circuitID: SessionReference.bigRacePrefix + name, kind: .race)
    }

    fileprivate var asRace: Race {
        var race = Race(
            name: name, circuitID: reference.circuitID, circuitName: locality, locality: locality, country: country,
            timeZoneID: timeZone.identifier, sessions: [Session(kind: .race, time: start)])
        if isCancelled { race.status = .cancelled }
        return race
    }
}

extension SessionReference {
    /// No circuit in a calendar has such an ID.
    fileprivate static let bigRacePrefix = "big race: "

    var isBigRace: Bool { circuitID.hasPrefix(Self.bigRacePrefix) }
}

extension ReminderSettings {
    /// Whether a notification is still to come for one of these races.
    public func notifies(ofAnyOf races: [BigRace], at now: Date) -> Bool {
        races.contains { $0.isAhead(at: now) && reminder(for: $0) == .notification }
    }

    /// What the person chose for this race.
    public func reminder(for race: BigRace) -> BigRaceReminder {
        if answers.last(where: { $0.session == race.reference })?.isYes == true { return .alarm }
        return notifiedBigRaces.contains(race.reference) ? .notification : .off
    }

    /// An alarm is the same yes as for a session at night, so that it can be changed and removed in the same place.
    public mutating func setReminder(_ reminder: BigRaceReminder, for race: BigRace) {
        answers.removeAll { $0.session == race.reference }
        notifiedBigRaces.remove(race.reference)
        switch reminder {
        case .off: break
        case .notification: notifiedBigRaces.insert(race.reference)
        case .alarm: answer(true, for: race.reference)
        }
    }
}

extension ReminderPlan {
    /// When the alarm for this race rings. Nil if none is set.
    public func alarmDate(for race: BigRace) -> Date? { alarms.first { $0.session == race.reference }?.fireDate }

    /// When the notification for this race comes, also in the place of an alarm. Nil if there is none.
    public func notificationDate(for race: BigRace) -> Date? {
        let id = PlannedNotification.id(of: race.reference)
        return notifications.first { $0.id == id }?.fireDate
    }

    /// Whether the notification for this race waits, because iOS has no room for it beside those of the Grands Prix.
    public func isWaiting(_ race: BigRace) -> Bool { waiting.contains(race.reference) }

    /// Whether iOS did not take the alarm for this race.
    public func isUnset(_ race: BigRace) -> Bool { unset.contains { $0.session == race.reference } }
}

extension ReminderPlanner {
    /// Plans what was asked for, by day and by night. Without a start time there is nothing to plan.
    mutating func add(_ race: BigRace) {
        guard let start = race.start.start, start > now else { return }
        let reference = race.reference
        let mark = SessionMark(session: reference, start: start)
        guard !record.rang.contains(mark) else { return }
        switch settings.reminder(for: race) {
        case .off: break
        case .notification:
            if access.canNotify { addNotification(for: mark, raceName: race.name, isConfirmed: true) }
        case .alarm:
            let lead = settings.ownLead(for: reference) ?? settings.alarmLead
            plan.alarmLeads[reference] = lead
            let pending = record.alarms.first { $0.session == reference }?.fireDate
            guard let ringsAt = fireDate(start: start, lead: lead, pending: pending) else { return }
            add(
                SessionAlarm(
                    session: reference, raceName: race.name, kind: .race, isConfirmed: true, start: start,
                    fireDate: ringsAt))
        }
    }

    /// The race that this session belongs to now, of the season or of the big ones.
    func race(of session: SessionReference) -> Race? {
        guard session.isBigRace else { return season.race(of: session) }
        return bigRaces.first { $0.reference == session }?.asRace
    }

    /// The same for its start.
    func startState(of session: SessionReference) -> StartState? {
        race(of: session).map { StartState(of: session.kind, in: $0) }
    }

    /// Whether this belongs to a big race that the person has turned off: all of them, or only its series. That is no
    /// news to them.
    func isTurnedOff(_ session: SessionReference) -> Bool {
        session.isBigRace && (bigRaces.isEmpty || hiddenBigRaces.contains { $0.reference == session })
    }
}
