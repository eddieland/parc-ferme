import Foundation

/// What someone chose about a reminder for a big race.
public enum BigRaceReminder: Hashable, Sendable {
    case off, notification, alarm
}

extension BigRace {
    /// The race as the reminders know it. The rest of the app never sees it among the Grands Prix.
    var reference: SessionReference { reference(for: nil) }

    func reference(for keyTime: RaceKeyTime?) -> SessionReference {
        SessionReference(
            year: day.year, race: name, circuitID: SessionReference.bigRacePrefix + name, kind: .race, keyTime: keyTime)
    }

    fileprivate func asRace(for keyTime: RaceKeyTime?) -> Race {
        var time: SessionTime? = start
        if let keyTime, start.start != nil { time = keyTimeDate(for: keyTime).map(SessionTime.at) }
        let sessions = time.map { [Session(kind: .race, time: $0)] } ?? []
        var race = Race(
            name: name, circuitID: reference.circuitID, circuitName: locality, locality: locality, country: country,
            timeZoneID: timeZone.identifier, sessions: sessions)
        if isCancelled { race.status = .cancelled }
        return race
    }
}

extension SessionReference {
    /// No circuit in a calendar has such an ID.
    fileprivate static let bigRacePrefix = "big race: "

    var isBigRace: Bool { circuitID.hasPrefix(Self.bigRacePrefix) }

    /// The big race a suggestion opens, if it is still in the list.
    public var bigRaceID: BigRace.ID? { BigRace.bundled.first { $0.reference == self }?.id }

    func title(start: Date, at date: Date) -> String {
        if let keyTime { return String(localized: keyTime.title) }
        return kind.title(start: start, at: date)
    }
}

extension ReminderSettings {
    /// Whether a notification is still to come for one of these races.
    public func notifies(ofAnyOf races: [BigRace], at now: Date) -> Bool {
        races.contains { race in
            guard !race.isCancelled else { return false }
            if race.isAhead(at: now), reminder(for: race) == .notification { return true }
            return RaceKeyTime.allCases.contains { keyTime in
                reminder(for: race, keyTime: keyTime) == .notification
                    && race.keyTimeDate(for: keyTime).map { $0 > now } == true
            }
        }
    }

    /// What the person chose for this race, with no reminder as the default.
    public func reminder(for race: BigRace, keyTime: RaceKeyTime? = nil) -> BigRaceReminder {
        reminderChoice(for: race, keyTime: keyTime) ?? .off
    }

    /// Nil until the person has chosen something. An explicit No is a choice too.
    public func reminderChoice(for race: BigRace, keyTime: RaceKeyTime? = nil) -> BigRaceReminder? {
        let reference = race.reference(for: keyTime)
        let answer = answers.last { $0.session == reference }?.isYes
        if answer == true { return .alarm }
        if notifiedBigRaces.contains(reference) { return .notification }
        return answer == nil ? nil : .off
    }

    /// An alarm is the same yes as for a session at night, so that it can be changed and removed in the same place.
    public mutating func setReminder(_ reminder: BigRaceReminder, for race: BigRace, keyTime: RaceKeyTime? = nil) {
        let reference = race.reference(for: keyTime)
        notifiedBigRaces.remove(reference)
        switch reminder {
        case .off: answer(false, for: reference)
        case .notification:
            answers.removeAll { $0.session == reference }
            notifiedBigRaces.insert(reference)
        case .alarm: answer(true, for: reference)
        }
    }
}

extension ReminderPlan {
    /// When the alarm for this race rings. Nil if none is set.
    public func alarmDate(for race: BigRace, keyTime: RaceKeyTime? = nil) -> Date? {
        let reference = delivery(for: race.reference(for: keyTime))
        return alarms.first { $0.session == reference }?.fireDate
    }

    /// When the notification for this race comes, also in the place of an alarm. Nil if there is none.
    public func notificationDate(for race: BigRace, keyTime: RaceKeyTime? = nil) -> Date? {
        let id = PlannedNotification.id(of: delivery(for: race.reference(for: keyTime)))
        return notifications.first { $0.id == id }?.fireDate
    }

    /// Whether the notification for this race waits, because iOS has no room for it beside those of the Grands Prix.
    public func isWaiting(_ race: BigRace, keyTime: RaceKeyTime? = nil) -> Bool {
        waiting.contains(delivery(for: race.reference(for: keyTime)))
    }

    /// Whether iOS did not take the alarm for this race.
    public func isUnset(_ race: BigRace, keyTime: RaceKeyTime? = nil) -> Bool {
        unset.contains { $0.session == race.reference(for: keyTime) }
    }
}

extension ReminderPlanner {
    /// Plans what was asked for, by day and by night. Without a start time there is nothing to plan.
    mutating func add(_ race: BigRace) {
        if let start = race.start.start { add(race, at: start, keyTime: nil) }
        for keyTime in RaceKeyTime.allCases where settings.reminder(for: race, keyTime: keyTime) != .off {
            guard let date = race.keyTimeDate(for: keyTime) else { continue }
            add(race, at: date, keyTime: keyTime)
        }
        if race.coordinates != nil { shareDeliveries(for: race.reference) }
    }

    private mutating func add(_ race: BigRace, at start: Date, keyTime: RaceKeyTime?) {
        guard start > now else { return }
        let reference = race.reference(for: keyTime)
        let mark = SessionMark(session: reference, start: start)
        guard !record.rang.contains(mark) else { return }
        switch settings.reminder(for: race, keyTime: keyTime) {
        case .off: break
        case .notification:
            if access.canNotify {
                addNotification(for: mark, raceName: race.name, isConfirmed: true, lead: keyTime == nil ? nil : 0)
            }
        case .alarm:
            let lead = keyTime == nil ? settings.ownLead(for: reference) ?? settings.alarmLead : 0
            plan.alarmLeads[reference] = lead
            let pending = record.alarms.first { $0.session == reference }?.fireDate
            guard let ringsAt = fireDate(start: start, lead: lead, pending: pending) else { return }
            add(
                SessionAlarm(
                    session: reference, raceName: race.name, kind: .race, isConfirmed: true, start: start,
                    fireDate: ringsAt))
        }
    }

    /// A single delivery per race and minute. A ringing alarm takes precedence over a notification.
    private mutating func shareDeliveries(for race: SessionReference) {
        var first: [Date: SessionReference] = [:]
        var shared: [SessionReference: SessionReference] = [:]
        func belongs(_ session: SessionReference) -> Bool {
            session.circuitID == race.circuitID && session.year == race.year
        }
        func isExtra(_ session: SessionReference, at date: Date) -> Bool {
            guard belongs(session) else { return false }
            // Both the start in the calendar and the solar calculations give whole minutes.
            if let winner = first[date] {
                shared[session] = winner
                return true
            }
            first[date] = session
            return false
        }
        plan.alarms.removeAll { isExtra($0.session, at: $0.fireDate) }
        let ringTimes = first
        plan.notifications.removeAll { notification in
            guard let mark = notification.marks.first else { return false }
            return isExtra(mark.session, at: notification.fireDate)
        }
        plan.unset.removeAll { alarm in
            guard belongs(alarm.session), let winner = ringTimes[alarm.fireDate] else { return false }
            shared[alarm.session] = winner
            return true
        }
        plan.shared.merge(shared) { current, _ in current }
    }

    /// The race that this session belongs to now, of the season or of the big ones.
    func race(of session: SessionReference) -> Race? {
        guard session.isBigRace else { return season.race(of: session) }
        return bigRaces.first { $0.reference(for: session.keyTime) == session }?.asRace(for: session.keyTime)
    }

    /// The same for its start.
    func startState(of session: SessionReference) -> StartState? {
        race(of: session).map { StartState(of: session.kind, in: $0) }
    }

    /// Whether this belongs to a big race that the person has turned off: all of them, or only its series. That is no
    /// news to them.
    func isTurnedOff(_ session: SessionReference) -> Bool {
        session.isBigRace
            && (bigRaces.isEmpty || hiddenBigRaces.contains { $0.reference(for: session.keyTime) == session })
    }
}
