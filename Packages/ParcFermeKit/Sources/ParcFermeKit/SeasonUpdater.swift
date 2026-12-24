import Foundation

/// Fetches the season from the API, at most a few times a day, and the standings after a race or a Sprint.
///
/// The app and the widget extension each have one. They share the limit through the store.
public actor SeasonUpdater {
    /// How long to leave the API alone after an answer, near a race weekend, and after a failure.
    static let usualWait: TimeInterval = 24 * 3600
    static let raceWeekWait: TimeInterval = 12 * 3600
    static let failureWait: TimeInterval = 6 * 3600
    /// While the result of a race or a Sprint is not there yet: on the first day, and after that.
    static let resultsWait: TimeInterval = 3 * 3600
    static let lateResultsWait: TimeInterval = 12 * 3600
    /// After no answer at all, as on a weak signal: short, so that a failure in the widget does not hold up the app.
    static let noAnswerWait: TimeInterval = 15 * 60
    /// The longest wait the server can ask for. Anything above it is taken for a mistake.
    static let longestWait: TimeInterval = 7 * 24 * 3600

    private let store: SeasonStore
    private let client: JolpicaClient
    private let now: @Sendable () -> Date
    private var running: [SeasonStore.Subject: Task<Bool, Never>] = [:]

    /// `now` is the clock. Tests pass their own.
    public init(store: SeasonStore, client: JolpicaClient, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.client = client
        self.now = now
    }

    /// Asks the API if enough time has passed, and saves the answer. Returns whether an answer was saved.
    ///
    /// Call it as often as you like. It does nothing until it is due, also across launches. Callers at the same time
    /// share one request and its result.
    ///
    /// A caller that is cancelled does not stop it: the request may be sent already, and its answer is worth keeping.
    @discardableResult
    public func refresh(_ subject: SeasonStore.Subject = .calendar) async -> Bool {
        if let task = running[subject] { return await task.value }
        let task = Task { await refreshIfDue(subject) }
        running[subject] = task
        defer { running[subject] = nil }
        return await task.value
    }

    private func refreshIfDue(_ subject: SeasonStore.Subject) async -> Bool {
        let start = now()
        if subject == .standings, !store.standingsAreDue(at: start) { return false }
        // Noted before asking, so that a crash or a second caller cannot cause more requests.
        guard store.startAttempt(SeasonStore.Attempt(date: start, wait: Self.failureWait), for: subject) else {
            return false
        }

        let (hasNews, wait) =
            switch subject {
            case .calendar: await fetchCalendar(at: start)
            case .standings: await fetchStandings(at: start)
            }
        store.finishAttempt(SeasonStore.Attempt(date: start, wait: wait), for: subject)
        return hasNews
    }

    /// How long to leave the API alone after this error. If the server says how long, that is noted for every subject.
    private func wait(after error: any Error, at now: Date) -> TimeInterval {
        if let error = error as? URLError {
            return Self.neverLeftTheDevice.contains(error.code) ? 0 : Self.noAnswerWait
        }
        if error.retryAfter > 0 { store.noteRefusal(SeasonStore.Attempt(date: now, wait: error.retryAfter)) }
        return max(Self.failureWait, error.retryAfter)
    }

    /// Returns whether there is news, and how long to leave the API alone now.
    private func fetchStandings(at now: Date) async -> (hasNews: Bool, wait: TimeInterval) {
        let schedule = store.seasons(around: now).standingsSchedule(at: now)
        do {
            var hasNews = try await fetchStandings(year: schedule.year, for: schedule.last, at: now)
            // Before the first result of a season, a new device shows the last one.
            if !hasNews, store.latestStandings(at: now) == nil {
                hasNews = try await fetchStandings(year: schedule.year - 1, for: nil, at: now)
            }
            guard let last = schedule.last, store.standings(year: schedule.year)?.includes(last) != true else {
                return (hasNews, Self.failureWait)
            }
            return (hasNews, now < last.end + 86400 ? Self.resultsWait : Self.lateResultsWait)
        } catch {
            return (false, wait(after: error, at: now))
        }
    }

    /// Asks for both tables of this season and saves them. Returns whether they are new.
    private func fetchStandings(year: Int, for session: ScoringSession?, at now: Date) async throws -> Bool {
        let old = store.standings(year: year)
        guard let drivers = try await client.driverStandings(year: year, now: now) else { return false }
        // One request less while the result is not there yet.
        if let old, let session, !old.includes(session), old.standings.round == drivers.round,
            old.standings.drivers == drivers.rows
        {
            _ = store.save(.updated(old, old.standings, at: now), from: now)
            return false
        }
        // Only together: a table without the other, or from another round, waits for the next time.
        guard let constructors = try await client.constructorStandings(year: year, now: now),
            constructors.round == drivers.round
        else { return false }
        let standings = Standings(
            year: year, round: drivers.round, drivers: drivers.rows, constructors: constructors.rows)
        return store.save(.updated(old, standings, at: now), from: now) && old?.standings != standings
    }

    /// Returns whether an answer was saved, and how long to leave the API alone now.
    private func fetchCalendar(at now: Date) async -> (hasNews: Bool, wait: TimeInterval) {
        let year = store.yearToFetch(at: now)
        var record: SeasonRecord?
        do {
            let races = try await client.races(year: year, now: now)
            if !races.isEmpty {
                let new = SeasonRecord.updated(store.record(year: year), year: year, races: races, at: now)
                guard store.save(new, from: now) else { return (false, Self.failureWait) }
                record = new
            }
        } catch {
            return (false, wait(after: error, at: now))
        }

        var wait = Self.usualWait
        if let next = store.nextSession(after: now), next.isWithin(days: 4, of: now) { wait = Self.raceWeekWait }
        if var record, isMissingAnUpcomingRace(year: year, at: now) {
            // Without this answer the race is only "not confirmed", which can wait until the next time.
            do {
                record.cancelled = try await client.cancelledRaces(year: year, now: now)
                _ = store.save(record, from: now)
            } catch {
                if error.retryAfter > 0 { wait = max(wait, self.wait(after: error, at: now)) }
            }
        }
        return (record != nil, wait)
    }

    private static let neverLeftTheDevice: Set<URLError.Code> = [
        .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff,
    ]

    /// Whether a race that is still to come is in an older list or the published calendar, but not in the latest list.
    private func isMissingAnUpcomingRace(year: Int, at now: Date) -> Bool {
        store.season(year: year)?.races.contains { $0.status != .scheduled && $0.nextSession(after: now) != nil }
            ?? false
    }
}

extension Error {
    fileprivate var retryAfter: TimeInterval {
        if case .refused(_, let wait?) = self as? JolpicaClient.Failure {
            min(wait, SeasonUpdater.longestWait)
        } else {
            0
        }
    }
}

extension NextSession {
    fileprivate func isWithin(days: Double, of now: Date) -> Bool {
        let date = start ?? session.time.day(in: .gmt).start(in: .gmt)
        return date.timeIntervalSince(now) < days * 24 * 3600
    }
}
