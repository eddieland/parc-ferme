import Foundation

/// The calendar in the app, from official pages.
public struct PublishedCalendar: Decodable, Sendable {
    let year: Int
    let published: Day
    let races: [Race]

    public static let bundled: [Self] = {
        guard let url = Bundle.module.url(forResource: "season-2027", withExtension: "json") else {
            fatalError("The bundled calendar is missing")
        }
        do {
            return [try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))]
        } catch {
            fatalError("The bundled calendar cannot be read: \(error)")
        }
    }()
}

/// The season on this device: what the API said last, or else the calendar in the app. And the standings.
///
/// It only reads files, so a widget can use it at any time. `SeasonUpdater` does the fetching.
public struct SeasonStore: Sendable {
    private let folder: URL
    private let published: [PublishedCalendar]

    public init(folder: URL, published: [PublishedCalendar] = PublishedCalendar.bundled) {
        self.folder = folder
        self.published = published
    }

    /// The store in the App Group, or in the bundle's own container in a build without that entitlement.
    public static let shared = Self(
        folder: (AppIdentity.current.sharedContainerURL?.appending(path: "Library/Application Support")
            ?? .applicationSupportDirectory).appending(path: "Season"))

    /// What the person has chosen for single sessions.
    public var choices: SessionChoicesStore { SessionChoicesStore(folder: folder) }

    /// The next session and when it starts, or nil when the season is over and the next one is not known yet.
    ///
    /// It never uses the network. A widget's timeline comes from `upNexts(from:bigRaces:in:limit:)`.
    public func nextSession(after now: Date) -> NextSession? { seasons(around: now).nextSession(after: now) }

    /// The season to show: the one being run, or, once its last race has ended, the next one as soon as it is known.
    public func season(at now: Date) -> Season? { seasons(around: now).season(at: now) }

    /// The same, but it throws if there is a file that cannot be read, as before the first unlock after a restart.
    ///
    /// `season(at:)` gives the calendar in the app then. That will do on a screen, but notifications would go back to
    /// its times.
    public func readableSeason(at now: Date) throws -> Season? {
        let year = Day(now, in: .gmt).year
        for year in year - 1...year + 1 {
            do {
                _ = try Data(contentsOf: url("season-\(year)"))
            } catch CocoaError.fileReadNoSuchFile {
                continue
            }
        }
        _ = try choices.choices()
        return season(at: now)
    }

    /// The season to ask the API for.
    func yearToFetch(at now: Date) -> Int { seasons(around: now).yearToFetch(at: now) }

    /// Reads every season that matters from last year on, once, so that many answers can come from the same data. With
    /// the person's own starts.
    func seasons(around now: Date, also others: Set<Int> = []) -> KnownSeasons {
        let year = Day(now, in: .gmt).year
        let years = Set(year - 1...year + 2).union(published.last.map { [$0.year] } ?? []).union(others)
        let choices = (try? choices.choices()) ?? SessionChoices()
        return KnownSeasons(seasons: years.sorted().compactMap(season(year:)).map { $0.with(choices) })
    }

    /// The official calendar, without what the person has chosen.
    func season(year: Int) -> Season? {
        if let record = record(year: year) { return record.season(published: publishedRaces(year: year)) }
        return published.last { $0.year == year }.map { calendar in
            Season(year: year, races: calendar.races, source: .bundled(calendar.published))
        }
    }

    /// The races of the calendar in the app, or none if it has another year.
    func publishedRaces(year: Int) -> [Race] { published.last { $0.year == year }?.races ?? [] }

    // MARK: Files

    /// Nil if there is no file, or it is damaged or from another version of the app: the next fetch replaces it.
    func record(year: Int) -> SeasonRecord? {
        guard let record: SeasonRecord = read("season-\(year)"), record.version == SeasonRecord.currentVersion,
            record.year == year, !record.races.isEmpty
        else { return nil }
        return record
    }

    /// Whether there is one, readable or not.
    func hasCalendarFile(year: Int) -> Bool {
        FileManager.default.fileExists(atPath: url("season-\(year)").path(percentEncoded: false))
    }

    /// Saves the answer to the attempt that started at this time. Returns whether it did.
    func save(_ record: SeasonRecord, from start: Date) -> Bool {
        whileLatest(start, for: .calendar) { try write(record, "season-\(record.year)") }
    }

    /// Nil as for `record(year:)`.
    func standings(year: Int) -> StandingsRecord? {
        guard let record: StandingsRecord = read("standings-\(year)"),
            record.version == StandingsRecord.currentVersion, record.standings.year == year
        else { return nil }
        return record
    }

    /// Saves both tables, and keeps the older ones that still show while the result is covered.
    func save(_ record: StandingsRecord, from start: Date) -> Bool {
        whileLatest(start, for: .standings) {
            let year = record.standings.year
            let now = max(record.fetchedAt, record.changedAt)
            var record = record
            var results = try shownResults()
            // Nobody knows which race it has. Later than this it did not change, so all that began until now counts.
            if known([record], results, at: now).counted(in: record) == nil {
                record = StandingsRecord(standings: record.standings, fetchedAt: record.fetchedAt, changedAt: now)
            }
            let records = earlierStandings(year: year) + [standings(year: year), record].compactMap(\.self)
            if results.showsAlways {
                results.lifted.formUnion(known(records, results, at: now).older)
                try write(results, Self.resultsFile)
            }
            let needed = known(records, results, at: now).needed
            // First, so that the older ones are never lost in between.
            try write(needed.dropLast(), "earlier-standings-\(year)")
            try write(record, "standings-\(year)")
        }
    }

    /// The tables of a season from before the latest one, the oldest first.
    func earlierStandings(year: Int) -> [StandingsRecord] {
        let records: [StandingsRecord] = read("earlier-standings-\(year)") ?? []
        return records.filter { $0.version == StandingsRecord.currentVersion && $0.standings.year == year }
    }

    private static let resultsFile = "shown-results"

    /// Which results may show. It throws as `SessionChoicesStore.choices()` does. A damaged file covers everything.
    func shownResults() throws -> ShownResults {
        do {
            return try JSONDecoder().decode(ShownResults.self, from: Data(contentsOf: url(Self.resultsFile)))
        } catch CocoaError.fileReadNoSuchFile {
            return ShownResults()
        } catch is DecodingError {
            return ShownResults()
        }
    }

    /// Returns whether they are different now.
    @discardableResult
    func changeShownResults(_ edit: (inout ShownResults) -> Void) throws -> Bool {
        // The widgets change them too, when they save a table.
        try whileLocked(lock) {
            let old = try shownResults()
            var new = old
            edit(&new)
            if new != old { try write(new, Self.resultsFile) }
            return new != old
        }
    }

    /// What is asked for by itself, each with its own note of the last attempt.
    public enum Subject: Sendable {
        case calendar, standings

        fileprivate var note: String {
            switch self {
            case .calendar: "last-attempt"
            case .standings: "last-standings-attempt"
            }
        }
    }

    /// When the API was last asked, and how long to leave it alone after that.
    struct Attempt: Codable, Equatable {
        let date: Date
        var wait: TimeInterval
        /// Nil after a failure, while the request is under way, and in a file of an older version.
        var outcome: Outcome?

        enum Outcome: String, Codable { case answerSaved }

        /// A date well in the future means that the device's clock was wrong then or is wrong now, so it does not
        /// count.
        func allowsAnother(at now: Date) -> Bool {
            date.timeIntervalSince(now) > 3600 || now.timeIntervalSince(date) >= wait
        }
    }

    var lastAttempt: Attempt? { lastAttempt(for: .calendar) }

    func lastAttempt(for subject: Subject) -> Attempt? { read(subject.note) }

    /// The last time the server said how long to wait. That holds for every subject.
    var lastRefusal: Attempt? { read("last-refusal") }

    func noteRefusal(_ refusal: Attempt) {
        _ = withLock {
            // One that wakes up late does not shorten a newer one.
            if let known = lastRefusal, known.date + known.wait > refusal.date + refusal.wait,
                !known.allowsAnother(at: refusal.date)
            {
                return false
            }
            return (try? write(refusal, "last-refusal")) != nil
        }
    }

    /// Notes this attempt if enough time has passed since the last one. Returns whether the API may be asked now.
    ///
    /// After an answer, `soonest` can shorten the wait: that is for someone who looks at the app. A change that the
    /// iPhone has found ends it on the watch. Neither counts after a failure, or when the server said how long to wait.
    ///
    /// The app and the widget extension both ask, so the check and the note happen under a file lock. The lock is held
    /// only for that and never during a request: iOS ends an app that is suspended with a lock in the App Group.
    func startAttempt(
        _ attempt: Attempt, for subject: Subject = .calendar, soonest: TimeInterval = .infinity
    ) -> Bool {
        withLock {
            var last = lastAttempt(for: subject)
            if let note = last, note.outcome == .answerSaved {
                let isOutdated = subject == .calendar && isOutdated(note, at: attempt.date)
                last?.wait = isOutdated ? 0 : min(note.wait, soonest)
            }
            let notes = [last, lastRefusal].compactMap(\.self)
            guard notes.allSatisfy({ $0.allowsAnother(at: attempt.date) }) else { return false }
            // If it cannot be noted, nothing would limit the requests, so there are none.
            return (try? write(attempt, subject.note)) != nil
        }
    }

    /// When the iPhone last found a change in the calendar, as the watch has heard from it. Nil on the iPhone.
    var phoneChange: Date? {
        get { read("phone-change") }
        nonmutating set { try? write(newValue, "phone-change") }
    }

    /// Whether the iPhone has found a change since this answer. A date in the future is that of a wrong clock, and
    /// would allow one request after the other.
    private func isOutdated(_ answer: Attempt, at now: Date) -> Bool {
        phoneChange.map { answer.date < $0 && $0 <= now } ?? false
    }

    /// When this device last found a change in the calendar that is shown, to tell the watch.
    public func lastCalendarChange(at now: Date) -> Date? { season(at: now)?.moves.map(\.noticed).max() }

    /// Notes how long to wait after an attempt that has ended.
    func finishAttempt(_ attempt: Attempt, for subject: Subject = .calendar) {
        _ = whileLatest(attempt.date, for: subject) { try write(attempt, subject.note) }
    }

    /// Does this only if no other attempt has started since. Returns whether it was done.
    ///
    /// An app can be suspended during its request and wake up hours later. By then the widget may have asked again, and
    /// what it saved must stay: its answer is newer, and so is the wait that the server asked for.
    private func whileLatest(_ start: Date, for subject: Subject, _ work: () throws -> Void) -> Bool {
        withLock { lastAttempt(for: subject)?.date == start && (try? work()) != nil }
    }

    private func withLock(_ work: () -> Bool) -> Bool {
        (try? whileLocked(lock, work)) ?? false
    }

    private var lock: URL { url("last-attempt").appendingPathExtension("lock") }

    /// When a widget, or the app in the background, should next try to fetch: once that is allowed again, but not all
    /// the time while the device is offline.
    public func nextFetch(after now: Date) -> Date {
        let soonest = now + checkSchedule(around: now).failureWait(at: now)
        // A note that a wrong clock has left in the future does not count.
        guard let last = lastAttempt, !last.allowsAnother(at: now) else { return soonest }
        return max(last.date + last.wait, soonest)
    }

    private func url(_ name: String) -> URL { folder.appending(path: "\(name).json") }

    private func read<Value: Decodable>(_ name: String) -> Value? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write(_ value: some Encodable, _ name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url(name), options: .atomic)
    }
}

/// The seasons on this device at one moment, in order.
struct KnownSeasons {
    let seasons: [Season]

    func nextSession(after now: Date) -> NextSession? { withSessionsLeft(at: now)?.nextSession(after: now) }

    /// See `SeasonStore.season(at:)`.
    func season(at now: Date) -> Season? {
        let year = Day(now, in: .gmt).year
        if let season = season(year: year), !season.isOver(at: now) { return season }
        return withSessionsLeft(at: now) ?? [year + 1, year, year - 1].lazy.compactMap(season(year:)).first
            ?? seasons.last
    }

    func yearToFetch(at now: Date) -> Int {
        let year = Day(now, in: .gmt).year
        // A season goes on until a day after its last session, which can start late or be put off. A cancelled one
        // counts too: it can be held after all.
        let running = seasons.first { season in
            season.year <= year + 1 && season.races.flatMap(\.starts).contains { $0.latest + 86400 > now }
        }
        return running?.year ?? (season(year: year) == nil ? year : year + 1)
    }

    func season(year: Int) -> Season? { seasons.first { $0.year == year } }

    private func withSessionsLeft(at now: Date) -> Season? {
        let year = Day(now, in: .gmt).year
        return [year, year + 1].lazy.compactMap(season(year:)).first { $0.nextSession(after: now) != nil }
    }
}
