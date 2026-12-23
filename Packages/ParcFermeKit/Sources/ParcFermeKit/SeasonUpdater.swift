import Foundation

/// Fetches the season from the API, at most a few times a day.
public actor SeasonUpdater {
    /// How long to leave the API alone after an answer, near a race weekend, and after a failure.
    static let usualWait: TimeInterval = 24 * 3600
    static let raceWeekWait: TimeInterval = 12 * 3600
    static let failureWait: TimeInterval = 6 * 3600
    /// The longest wait the server can ask for. Anything above it is taken for a mistake.
    static let longestWait: TimeInterval = 7 * 24 * 3600

    private let store: SeasonStore
    private let client: JolpicaClient
    private let now: @Sendable () -> Date
    private var running: Task<Bool, Never>?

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
    public func refresh() async -> Bool {
        if let running { return await running.value }
        let task = Task { await refreshIfDue() }
        running = task
        defer { running = nil }
        return await task.value
    }

    private func refreshIfDue() async -> Bool {
        let start = now()
        let previous = store.lastAttempt
        guard previous?.allowsAnother(at: start) ?? true else { return false }
        // Noted before asking, so that a crash or a second caller cannot cause more requests. If it cannot be noted,
        // nothing would limit the requests, so there are none.
        guard (try? store.save(SeasonStore.Attempt(date: start, wait: Self.failureWait))) != nil else { return false }

        let (hasNews, wait) = await fetch(at: start)
        try? store.save(SeasonStore.Attempt(date: start, wait: wait))
        return hasNews
    }

    /// Returns whether an answer was saved, and how long to leave the API alone now.
    private func fetch(at now: Date) async -> (hasNews: Bool, wait: TimeInterval) {
        let year = store.yearToFetch(at: now)
        var record: SeasonRecord?
        do {
            let races = try await client.races(year: year, now: now)
            if !races.isEmpty {
                let new = SeasonRecord.updated(store.record(year: year), year: year, races: races, at: now)
                try store.save(new)
                record = new
            }
        } catch let error as URLError where Self.neverLeftTheDevice.contains(error.code) {
            return (false, 0)
        } catch {
            return (false, max(Self.failureWait, error.retryAfter))
        }

        var wait = Self.usualWait
        if let next = store.nextSession(after: now), next.isWithin(days: 4, of: now) { wait = Self.raceWeekWait }
        if var record, isMissingAnUpcomingRace(year: year, at: now) {
            // Without this answer the race is only "not confirmed", which can wait until the next time.
            do {
                record.cancelled = try await client.cancelledRaces(year: year, now: now)
                try store.save(record)
            } catch {
                wait = max(wait, error.retryAfter)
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
