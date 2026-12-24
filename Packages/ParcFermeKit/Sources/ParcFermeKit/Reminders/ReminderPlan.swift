import Foundation

/// What iOS allows, as far as it matters for the plan.
public struct ReminderAccess: Equatable, Sendable {
    public var canNotify: Bool
    public var canSetAlarms: Bool
    /// The alarms that iOS has just refused, although alarms are allowed.
    var refused: Set<UUID> = []

    public init(canNotify: Bool, canSetAlarms: Bool) {
        self.canNotify = canNotify
        self.canSetAlarms = canSetAlarms
    }
}

/// Everything that should be pending at one moment.
public struct ReminderPlan: Equatable, Sendable {
    /// iOS keeps this many notifications for an app, and drops the others without a word.
    static let limit = 64
    /// iOS needs a moment to take something in. What is due sooner could be too late, and then never come.
    static let shortestNotice: TimeInterval = 5
    /// How long before the coming race weekend its night sessions are worth a question.
    static let offerTime: TimeInterval = 7 * 24 * 3600
    /// When to ask on the evening before: this long before the person goes to bed, or later if that has passed.
    static let eveningOffers: [TimeInterval] = [3 * 3600, 2 * 3600, 3600, 1800]

    /// In the order they come, and never more than iOS keeps.
    public internal(set) var notifications: [PlannedNotification] = []
    /// How many more there would be if iOS kept them.
    public internal(set) var left = 0
    /// Every alarm that has a yes, in the order they ring.
    public internal(set) var alarms: [SessionAlarm] = []
    /// The alarms that have a yes, but that iOS does not take. A notification comes in their place, if it can.
    public internal(set) var unset: [SessionAlarm] = []
    /// Whether each of those has its notification.
    public var isUnsetNotified: Bool {
        unset.allSatisfy { alarm in notifications.contains { $0.id == PlannedNotification.id(of: alarm.session) } }
    }

    /// How long before each session its alarm rings, or would ring, in minutes.
    public internal(set) var alarmLeads: [SessionReference: Int] = [:]
    /// The followed sessions at night that can still have an alarm, all season.
    public internal(set) var nights: [NightSession] = []
    /// The ones of the coming race weekend: the only ones to ask about in the app.
    public internal(set) var comingNights: [NightSession] = []
    /// What the app did to alarms by itself and the person has not dismissed yet, latest first.
    public internal(set) var changes: [AlarmChange] = []
    /// Sessions whose alarm is gone for a reason that can pass, although it still has a yes.
    var suspended: Set<SessionReference> = []

    /// Decides what should be pending. It is the one place that does, and it changes nothing itself.
    ///
    /// - Parameters:
    ///   - season: the season to follow.
    ///   - settings: what the person chose.
    ///   - record: what was pending after the last plan. What is due by now counts as sent, or as rung.
    ///   - access: what iOS allows.
    ///   - isOpen: whether the person is looking at the app, so that it can show a change itself.
    ///   - now: the moment to plan for.
    ///   - timeZone: where the person is. Their waking hours are on the clock there.
    ///   - locale: how to write dates and times.
    public init(
        season: Season, settings: ReminderSettings, record: ReminderRecord, access: ReminderAccess, isOpen: Bool,
        now: Date, timeZone: TimeZone, locale: Locale = .current
    ) {
        var planner = ReminderPlanner(
            season: season, settings: settings, record: record.advanced(to: now), access: access, isOpen: isOpen,
            now: now, timeZone: timeZone, locale: locale)
        planner.run()
        self = planner.plan
    }

    /// An empty plan, for the planner to fill.
    init() {
        // Every list is empty.
    }
}

/// Fills a plan, step by step.
private struct ReminderPlanner {
    let season: Season
    let settings: ReminderSettings
    let record: ReminderRecord
    let access: ReminderAccess
    let isOpen: Bool
    let now: Date
    let timeZone: TimeZone
    let locale: Locale

    private(set) var plan = ReminderPlan()
    private var hours: WakingHours { settings.wakingHours }

    init(
        season: Season, settings: ReminderSettings, record: ReminderRecord, access: ReminderAccess, isOpen: Bool,
        now: Date, timeZone: TimeZone, locale: Locale
    ) {
        self.season = season
        self.settings = settings
        // Under the names that the races have now.
        self.record = record.renamed(for: season)
        self.access = access
        self.isOpen = isOpen
        self.now = now
        self.timeZone = timeZone
        self.locale = locale
    }

    mutating func run() {
        for race in season.races where race.status != .cancelled {
            for session in race.sessions { add(session, of: race) }
        }
        plan.alarms.sort { ($0.fireDate, $0.name) < ($1.fireDate, $1.name) }
        plan.unset.sort { ($0.fireDate, $0.name) < ($1.fireDate, $1.name) }
        plan.nights.sort { $0.start < $1.start }
        findComingNights()
        addEveningOffers()
        addChanges()
        keepWhatFits()
    }

    // MARK: One session

    /// A session has an alarm, or else a notification, and never both.
    private mutating func add(_ session: Session, of race: Race) {
        guard let start = session.time.start, start > now else { return }
        let reference = season.reference(to: session.kind, of: race)
        let mark = SessionMark(session: reference, start: start)
        guard !record.rang.contains(mark) else { return }

        let isFollowed = settings.followed.contains(session.kind.group)
        let isAtNight = !hours.contains(start, in: timeZone)
        let answer = season.answer(for: reference, in: settings.answers)
        let hasRule = isFollowed && settings.rules.contains { $0.year == season.year && $0.group == session.kind.group }
        // By day the notification is enough. Without one, a yes to this very session still counts.
        let isNotified = settings.notifies && access.canNotify && isFollowed
        let wantsAlarm = answer.map { $0.isYes && (isAtNight || !isNotified) } ?? (hasRule && isAtNight)

        let pending = record.alarms.first { $0.session == reference }?.fireDate
        let lead = answer?.lead ?? settings.alarmLead
        plan.alarmLeads[reference] = lead
        let ringsAt = fireDate(start: start, lead: lead, pending: pending)
        if let ringsAt, isAtNight, isFollowed {
            plan.nights.append(
                NightSession(
                    session: reference, raceName: race.name, kind: session.kind,
                    isConfirmed: race.status == .scheduled, start: start, ringsAt: ringsAt,
                    answer: wantsAlarm ? .yes : answer == nil ? .open : .declined))
        }
        if wantsAlarm, let ringsAt {
            add(
                SessionAlarm(
                    session: reference, raceName: race.name, kind: session.kind,
                    isConfirmed: race.status == .scheduled, start: start, fireDate: ringsAt))
        } else if isNotified, !record.announced.contains(mark) {
            let pending = record.notifications.first { $0.id == PlannedNotification.id(of: reference) }?.fireDate
            guard let date = fireDate(start: start, lead: settings.lead, pending: pending) else { return }
            plan.notifications.append(
                PlannedNotification(
                    id: PlannedNotification.id(of: reference), kind: .session, fireDate: date,
                    title: session.kind.title(start: start, at: date),
                    body: race.status == .notConfirmed ? "\(race.name). Not confirmed." : race.name, marks: [mark]))
        }
    }

    private mutating func add(_ alarm: SessionAlarm) {
        if access.canSetAlarms, !access.refused.contains(alarm.id) {
            plan.alarms.append(alarm)
            return
        }
        plan.unset.append(alarm)
        // The person asked to be told at this time, so it comes then and not at the usual one.
        guard access.canNotify, !record.announced.contains(alarm.mark) else { return }
        plan.notifications.append(
            PlannedNotification(
                id: PlannedNotification.id(of: alarm.session), kind: .session, fireDate: alarm.fireDate,
                title: alarm.kind.title(start: alarm.start, at: alarm.fireDate),
                body: "\(alarm.raceName). The alarm could not be set.", marks: [alarm.mark]))
    }

    /// The chosen time before a session, or the next shorter choice if that has passed already.
    private func fireDate(start: Date, lead: Int, pending: Date?) -> Date? {
        for choice in [lead] + ReminderSettings.leads.filter({ $0 < lead }) {
            let date = start.addingTimeInterval(-60 * Double(choice))
            if isInTime(date, pending: pending) { return date }
        }
        return nil
    }

    /// What is already pending is left alone to the last second: if it moved now, it could come twice.
    private func isInTime(_ date: Date, pending: Date?) -> Bool {
        date > now.addingTimeInterval(ReminderPlan.shortestNotice) || (date > now && date == pending)
    }

    // MARK: Offers

    private mutating func findComingNights() {
        guard settings.offersAlarms, let race = season.nextSession(after: now)?.race else { return }
        plan.comingNights = plan.nights.filter { night in
            season.race(of: night.session) == race && night.start.timeIntervalSince(now) < ReminderPlan.offerTime
        }
    }

    /// One question for each night, on the evening before it.
    private mutating func addEveningOffers() {
        guard settings.offersAlarms, settings.offersInEvening, access.canNotify else { return }
        let open = plan.nights.filter { night in
            night.answer == .open
                && !record.offered.contains(SessionMark(session: night.session, start: night.start))
        }
        let nights = Dictionary(grouping: open) { hours.lastEnd(before: $0.start, in: timeZone) }
        for case (let bedtime?, let sessions) in nights {
            let id = "\(PlannedNotification.idPrefix)offer, \(sessions[0].session.id)"
            let pending = record.notifications.first { $0.id == id }?.fireDate
            let evening = ReminderPlan.eveningOffers.lazy.map { bedtime.addingTimeInterval(-$0) }
                .first { [hours, timeZone] in hours.contains($0, in: timeZone) && isInTime($0, pending: pending) }
            guard let evening else { continue }
            let asked = sessions.filter { $0.ringsAt > evening }
            guard !asked.isEmpty else { continue }
            plan.notifications.append(
                PlannedNotification(offer: asked, id: id, at: evening, in: timeZone, locale: locale))
        }
    }

    // MARK: Changes

    /// Compares the alarms with those that were set before, and says what is different without the person's doing.
    private mutating func addChanges() {
        var changes = record.changes.filter { $0.expires > now }.compactMap(updated)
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
            changes.insert(change(.setAgain, of: alarm, text: text(for: .setAgain, alarm), until: alarm.start), at: 0)
        }
        // A change that the person removed the alarm for themselves is settled.
        changes.removeAll { change in !isWanted(change.session) && season.race(of: change.session) != nil }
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
        }
        // The person may sleep at other hours by now, or be somewhere else.
        change.notifiesAt = change.notifiesAt.flatMap { [hours, timeZone] date in
            date > now ? hours.firstAwake(from: date, in: timeZone) : date
        }
        return change
    }

    /// Whether the person still has a yes for this session, given for itself or for all of its kind.
    private func isWanted(_ reference: SessionReference) -> Bool {
        // While its race is gone, no season can say under which name the answer was given.
        let answer =
            season.race(of: reference) == nil
            ? settings.answers.last { $0.session.isLike(reference) }
            : season.answer(for: reference, in: settings.answers)
        if let answer { return answer.isYes }
        return settings.followed.contains(reference.kind.group)
            && settings.rules.contains { $0.year == reference.year && $0.group == reference.kind.group }
    }

    private func change(of old: SessionAlarm) -> AlarmChange? {
        if let new = plan.alarms.first(where: { $0.session == old.session }) {
            let event: AlarmChange.Event
            if new.start != old.start {
                event = .moved
            } else if old.isConfirmed, !new.isConfirmed {
                event = .notConfirmed
            } else {
                return nil
            }
            return change(event, of: new, text: text(for: event, new), until: new.start)
        }
        guard isWanted(old.session) || season.race(of: old.session) == nil else { return nil }
        // Long enough for someone who gets no notifications and does not open the app every day.
        return change(
            .removed, of: old, text: "\(old.name): \(reasonForRemoval(of: old))",
            until: old.start.addingTimeInterval(7 * 24 * 3600))
    }

    private func change(_ event: AlarmChange.Event, of alarm: SessionAlarm, text: String, until expires: Date)
        -> AlarmChange
    {
        // Not at once if the person sleeps: the change can wait until they get up.
        let soon = now.addingTimeInterval(2 * ReminderPlan.shortestNotice)
        let awake = hours.firstAwake(from: soon, in: timeZone)
        return AlarmChange(
            session: alarm.session, event: event, name: alarm.name, text: text, notifiesAt: isOpen ? nil : awake,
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

    private func reasonForRemoval(of old: SessionAlarm) -> String {
        guard let race = season.race(of: old.session) else { return "the race is no longer in the calendar." }
        if race.status == .cancelled { return "the race is cancelled." }
        guard let session = race.sessions.first(where: { $0.kind == old.kind }) else {
            return "it is no longer part of the weekend."
        }
        guard let start = session.time.start else {
            return "its time is not known any more. The alarm comes back when it is."
        }
        if start <= now { return "it was moved to an earlier time and has started." }
        if plan.unset.contains(where: { $0.session == old.session }) {
            return access.canSetAlarms ? "iOS did not take it." : "alarms are off for this app in iOS Settings."
        }
        guard !record.rang.contains(SessionMark(session: old.session, start: start)) else {
            return "it is back at a time that the alarm has rung for already."
        }
        guard hours.contains(start, in: timeZone) else { return "it is about to start." }
        let isNotified = plan.notifications.contains { $0.id == PlannedNotification.id(of: old.session) }
        return "it now starts while you are awake\(isNotified ? ", so you get a notification instead" : "")."
    }

    // MARK: The limit

    /// Keeps the next ones. The last one says that it is the last, because nothing else would: others may be left out,
    /// have no time yet, or be in a season that is not out yet.
    private mutating func keepWhatFits() {
        plan.notifications.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        plan.left = max(0, plan.notifications.count - ReminderPlan.limit)
        plan.notifications.removeLast(plan.left)
        guard let last = plan.notifications.lastIndex(where: { $0.kind == .session }) else { return }
        plan.notifications[last].body +=
            plan.left > 0
            ? "\nThis is the last one planned. Open the app to get more."
            : "\nThis is the last one planned for now. Open the app from time to time, so that it can plan more."
    }
}

extension Season {
    /// The answer for a session, also if its race had another name or circuit when it was given.
    func answer(for session: SessionReference, in answers: [AlarmAnswer]) -> AlarmAnswer? {
        answers.last { current($0.session) == session }
    }

    /// The reference under the name that the session's race has now, or nil if the race is gone.
    func current(_ session: SessionReference) -> SessionReference? {
        race(of: session).map { reference(to: session.kind, of: $0) }
    }
}

extension SessionKind {
    /// "Race in 15 minutes". It says how long, not what time: that stays right in every time zone.
    func title(start: Date, at date: Date) -> String {
        let minutes = Int((start.timeIntervalSince(date) / 60).rounded())
        let name = String(localized: name)
        return switch minutes {
        case ...0: "\(name) starts now"
        case 1: "\(name) in 1 minute"
        case 60: "\(name) in 1 hour"
        default: "\(name) in \(minutes) minutes"
        }
    }

    /// As in "an alarm for the race".
    var inSentence: String {
        switch self {
        case .race: "the race"
        case .sprint: "the Sprint"
        case .qualifying: "qualifying"
        default: String(localized: name)
        }
    }
}
