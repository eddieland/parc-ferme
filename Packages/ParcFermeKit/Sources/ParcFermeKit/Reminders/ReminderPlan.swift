import Foundation

/// What iOS allows, as far as it matters for the plan.
public struct ReminderAccess: Equatable, Codable, Sendable {
    public var canNotify: Bool
    public var canSetAlarms: Bool
    /// The alarms that iOS has just refused, although alarms are allowed.
    var refused: Set<UUID> = []

    private enum CodingKeys: CodingKey { case canNotify, canSetAlarms }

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
    /// From this long before a race that only followers see, its notification has a place among the next ones, whatever
    /// else is planned.
    static let followedNotice: TimeInterval = 28 * 24 * 3600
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
    /// Whether each of those has its notification. One that waits for a place says so on its race's own screen.
    public var isUnsetNotified: Bool {
        unset.allSatisfy { alarm in
            let reference = delivery(for: alarm.session)
            return waiting.contains(reference)
                || notifications.contains { $0.id == PlannedNotification.id(of: reference) }
        }
    }
    /// Reminders whose notification iOS has no room for yet, when the race screen can say so.
    var waiting: Set<SessionReference> = []
    /// A reminder covered by another delivery for the same race at the same time.
    var shared: [SessionReference: SessionReference] = [:]

    func delivery(for reference: SessionReference) -> SessionReference { shared[reference] ?? reference }

    /// How long before each session its alarm rings, or would ring, in minutes.
    public internal(set) var alarmLeads: [SessionReference: Int] = [:]
    /// The followed sessions at night that can still have an alarm, all season.
    public internal(set) var nights: [NightSession] = []
    /// The ones of the coming race weekend: the only ones to ask about in the app.
    public internal(set) var comingNights: [NightSession] = []
    /// What the app did to alarms by itself and the person has not dismissed yet, latest first.
    public internal(set) var changes: [AlarmChange] = []
    /// The starts that have moved and that the person has not read about yet, the next one first.
    public internal(set) var news: [StartNews] = []
    /// When its calendar was fetched. It knows of no change after that.
    var fetched = Date.distantPast
    /// What the person knows about starts by now.
    var told: Set<ToldStart> = []
    /// Sessions whose alarm is gone for a reason that can pass, although it still has a yes.
    var suspended: Set<SessionReference> = []

    /// Decides what should be pending. It is the one place that does, and it changes nothing itself.
    ///
    /// - Parameters:
    ///   - season: the season to follow.
    ///   - bigRaces: the races of other series that may have a reminder. None if the person turned them off.
    ///   - settings: what the person chose.
    ///   - record: what was pending after the last plan. What is due by now counts as sent, or as rung.
    ///   - access: what iOS allows.
    ///   - isOpen: whether the person sees the list in the app that shows changes.
    ///   - now: the moment to plan for.
    ///   - timeZone: where the person is. Their waking hours are on the clock there.
    ///   - hiddenBigRaces: those that the app has and the person turned off, or whose series they do not follow.
    ///   - locale: how to write dates and times.
    public init(
        season: Season, bigRaces: [BigRace], settings: ReminderSettings, record: ReminderRecord,
        access: ReminderAccess, isOpen: Bool, now: Date, timeZone: TimeZone, hiddenBigRaces: [BigRace] = [],
        locale: Locale = .current
    ) {
        var planner = ReminderPlanner(
            season: season, bigRaces: bigRaces, hiddenBigRaces: hiddenBigRaces, settings: settings,
            record: record.advanced(to: now, canNotify: access.canNotify), access: access, isOpen: isOpen, now: now,
            timeZone: timeZone, locale: locale)
        planner.run()
        self = planner.plan
        fetched = season.fetched
    }

    /// An empty plan, for the planner to fill.
    init() {
        // Every list is empty.
    }
}

/// Fills a plan, step by step.
struct ReminderPlanner {
    let season: Season
    let bigRaces: [BigRace]
    let hiddenBigRaces: [BigRace]
    let settings: ReminderSettings
    let record: ReminderRecord
    let access: ReminderAccess
    let isOpen: Bool
    let now: Date
    let timeZone: TimeZone
    let locale: Locale

    var plan = ReminderPlan()
    /// What the person knows about starts, by session.
    var told: [SessionReference: ToldStart] = [:]
    /// The sessions whose move they will hear of with an alarm.
    var toldByAlarm: Set<SessionReference> = []
    var hours: WakingHours { settings.wakingHours }

    init(
        season: Season, bigRaces: [BigRace], hiddenBigRaces: [BigRace], settings: ReminderSettings,
        record: ReminderRecord, access: ReminderAccess, isOpen: Bool, now: Date, timeZone: TimeZone, locale: Locale
    ) {
        self.season = season
        self.bigRaces = bigRaces
        self.hiddenBigRaces = hiddenBigRaces
        self.settings = settings
        // Under the names that the races have now.
        self.record = record.renamed(for: season)
        told.learn(self.record.told, isRead: false)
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
        for race in bigRaces where !race.isCancelled { add(race) }
        plan.alarms.sort { ($0.fireDate, $0.name) < ($1.fireDate, $1.name) }
        plan.unset.sort { ($0.fireDate, $0.name) < ($1.fireDate, $1.name) }
        plan.nights.sort { $0.start < $1.start }
        findComingNights()
        addEveningOffers()
        addChanges()
        addNews()
        keepWhatFits()
        addBigRaceSuggestions()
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
                    isConfirmed: race.status == .scheduled, isOwn: session.own != nil, start: start, ringsAt: ringsAt,
                    answer: wantsAlarm ? .yes : answer == nil ? .open : .declined))
        }
        if wantsAlarm, let ringsAt {
            add(
                SessionAlarm(
                    session: reference, raceName: race.name, kind: session.kind,
                    isConfirmed: race.status == .scheduled, isOwn: session.own != nil, start: start,
                    fireDate: ringsAt))
        } else if isNotified {
            addNotification(
                for: mark, raceName: race.name, isConfirmed: race.status == .scheduled, isOwn: session.own != nil)
        }
    }

    /// At the usual time, unless it has come already.
    mutating func addNotification(
        for mark: SessionMark, raceName: String, isConfirmed: Bool, isOwn: Bool = false, lead: Int? = nil
    ) {
        guard !record.announced.contains(mark) else { return }
        let id = PlannedNotification.id(of: mark.session)
        let pending = record.notifications.first { $0.id == id }?.fireDate
        guard let date = fireDate(start: mark.start, lead: lead ?? settings.lead, pending: pending) else { return }
        plan.notifications.append(
            PlannedNotification(
                id: id, kind: .session, fireDate: date, title: mark.session.title(start: mark.start, at: date),
                body: raceName + (isConfirmed ? "" : ". Not confirmed.")
                    + (isOwn ? "\(isConfirmed ? "." : "") Your own time." : ""),
                marks: [mark]))
    }

    mutating func add(_ alarm: SessionAlarm) {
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
                title: alarm.session.title(start: alarm.start, at: alarm.fireDate),
                body: "\(alarm.raceName). \(alarm.isOwn ? "Your own time. " : "")The alarm could not be set.",
                marks: [alarm.mark]))
    }

    /// The chosen time before a session, or the next shorter choice if that has passed already.
    func fireDate(start: Date, lead: Int, pending: Date?) -> Date? {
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

    // MARK: The limit

    /// Keeps the next ones, but a race that only followers see gives way to the Grands Prix until it is close.
    ///
    /// The last one says that it is the last, because nothing else would: others may be left out,
    /// have no time yet, or be in a season that is not out yet.
    private mutating func keepWhatFits() {
        plan.notifications.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        plan.left = max(0, plan.notifications.count - ReminderPlan.limit)
        giveWay()
        let shared = Set(plan.shared.values)
        plan.waiting.formUnion(
            plan.notifications.suffix(plan.left).flatMap(\.marks).map(\.session)
                .filter { $0.keyTime != nil || shared.contains($0) })
        plan.notifications.removeLast(plan.left)
        guard let last = plan.notifications.lastIndex(where: { $0.kind == .session }) else { return }
        // Big races are asked for one by one. With nothing planned for the season, none has to follow them.
        let areAlone = plan.notifications.allSatisfy { $0.kind != .session || $0.marks.allSatisfy(\.session.isBigRace) }
        guard settings.notifies || plan.left > 0 || !areAlone else { return }
        plan.notifications[last].body +=
            plan.left > 0
            ? "\nThis is the last one planned. Open the app to get more."
            : "\nThis is the last one planned for now. Open the app from time to time, so that it can plan more."
    }

    /// Puts the races that only followers see behind the Grands Prix that would not fit.
    ///
    /// Such a race then needs another plan before it comes, and only opening the app is sure to make one. So it gives
    /// way only if a notification in the weeks before it can say so, and keeps its place otherwise.
    private mutating func giveWay() {
        let followed = Set(bigRaces.filter(\.isForFollowersOnly).map(\.reference.circuitID))
        func isFollowed(_ notification: PlannedNotification) -> Bool {
            notification.kind == .session && notification.marks.contains { followed.contains($0.session.circuitID) }
        }
        guard plan.left > 0, !followed.isEmpty else { return }
        var kept = Array(plan.notifications.prefix(ReminderPlan.limit))
        var others = Array(plan.notifications.dropFirst(ReminderPlan.limit))
        for race in kept.reversed() where isFollowed(race) {
            let notice = race.fireDate.addingTimeInterval(-ReminderPlan.followedNotice)
            // The first of those weeks, so that there is time to do it.
            let before = kept.firstIndex { other in
                other.kind == .session && !isFollowed(other) && other.fireDate >= notice
                    && other.fireDate < race.fireDate
            }
            // Only the very next one may move up: a race between them would be passed over without a word.
            guard notice > now, let before, let next = others.first, !isFollowed(next) else { continue }
            kept[before].body += "\nOpen the app, so that it can plan the reminder for \(race.marks[0].session.race)."
            kept.append(others.removeFirst())
            kept.removeAll { $0.id == race.id }
            others.append(race)
        }
        plan.waiting = Set(others.filter(isFollowed).flatMap(\.marks).map(\.session))
        plan.notifications = kept + others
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
