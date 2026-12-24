import Foundation

extension Race {
    /// The name without what follows "Grand Prix": a race that moves can gain a suffix, as "Bahrain Grand Prix in
    /// Malaysia" did in 2026.
    var event: String { Self.event(name) }

    static func event(_ name: String) -> String {
        let end = name.range(of: "Grand Prix", options: .caseInsensitive)?.lowerBound ?? name.endIndex
        return name[..<end].trimmingCharacters(in: .whitespaces).folding(
            options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Pairs each known race with the same race in the API's list, by index.
    ///
    /// Round numbers are no use: the API renumbers them when a race is cancelled. A race can change its name or its
    /// circuit, but one that changes both counts as another race.
    static func matches(of known: [Race], in listed: [Race]) -> [Int: Int] {
        var result: [Int: Int] = [:]
        var free = Set(listed.indices)
        let rules: [(Race, Race) -> Bool] = [
            { $0.event == $1.event && $0.circuitID == $1.circuitID },
            { $0.event == $1.event },
            { $0.circuitID == $1.circuitID },
        ]
        for isSame in rules {
            for (index, race) in known.enumerated() where result[index] == nil {
                let closest = free.filter { isSame(race, listed[$0]) }.min { a, b in
                    (race.distance(to: listed[a]), a) < (race.distance(to: listed[b]), b)
                }
                if let closest {
                    result[index] = closest
                    free.remove(closest)
                }
            }
        }
        return result
    }

    private func distance(to other: Race) -> TimeInterval {
        guard let day, let otherDay = other.day else { return .infinity }
        return abs(day.start(in: .gmt).timeIntervalSince(otherDay.start(in: .gmt)))
    }

    /// The API's race, with what only the published calendar knows added: nothing the API says is changed.
    /// At another circuit nothing published holds, not even the times.
    ///
    /// `timed` are the sessions for which the API has had a time once. A published time is older than that one, so it
    /// does not come back when the API takes its own away.
    func filled(from published: Race, timed: Set<SessionKind> = []) -> Race {
        guard circuitID == published.circuitID else { return self }
        var race = self
        race.timeZoneID = race.timeZoneID ?? published.timeZoneID
        race.note = race.note ?? published.note
        // A published time still holds if the API has only the date and the date is the same, at the venue or in UTC:
        // the API's dates are in UTC, but it does not say so for a date without a time.
        race.sessions = sessions.map { session in
            guard case .toBeConfirmed(let day) = session.time, !timed.contains(session.kind),
                let known = published.sessions.first(where: { $0.kind == session.kind }),
                [published.timeZone ?? .gmt, .gmt].contains(where: { known.time.day(in: $0) == day })
            else { return session }
            return known
        }
        // The API can list the race alone before it has the rest of the weekend.
        if sessions.count == 1, let day = race.day, day == published.day {
            race.sessions = published.sessions.filter { $0.kind != .race && !timed.contains($0.kind) } + race.sessions
        }
        return race
    }
}

/// What is kept from the API about one season.
struct SeasonRecord: Codable, Equatable {
    /// Raise it when a change makes older files unreadable or wrong. They are then ignored and fetched again.
    static let currentVersion = 1

    var version = currentVersion
    let year: Int
    var fetchedAt: Date
    /// The API's latest list.
    var races: [Race]
    /// Races that an earlier list had and the latest one does not.
    var dropped: [Race] = []
    /// The races that the API says are cancelled.
    var cancelled: [CancelledRace] = []
    /// When the API last said which ones those are.
    var askedForCancellations: Date?
    /// The sessions for which an older list had a time.
    var timed: Set<SessionReference> = []
    /// What the API has changed about the sessions' starts in the last days, oldest first.
    var moves: [StartMove] = []
}

extension SeasonRecord {
    /// Without the last three it is a file of an older version, or a newer one that says them in another way. The
    /// calendar itself still holds then.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        year = try values.decode(Int.self, forKey: .year)
        fetchedAt = try values.decode(Date.self, forKey: .fetchedAt)
        races = try values.decode([Race].self, forKey: .races)
        dropped = try values.decode([Race].self, forKey: .dropped)
        cancelled = try values.decode([CancelledRace].self, forKey: .cancelled)
        askedForCancellations = try? values.decode(Date.self, forKey: .askedForCancellations)
        timed = (try? values.decode(Set<SessionReference>.self, forKey: .timed)) ?? []
        moves = (try? values.decode([StartMove].self, forKey: .moves)) ?? []
    }
}

struct CancelledRace: Codable, Equatable {
    let name: String
    let circuitName: String

    var event: String { Race.event(name) }
}

extension SeasonRecord {
    /// The record after a new list from the API. Nothing is cancelled only because it is missing from the list.
    static func updated(_ old: SeasonRecord?, year: Int, races: [Race], at now: Date) -> SeasonRecord {
        let known = (old?.races ?? []) + (old?.dropped ?? [])
        let found = Race.matches(of: known, in: races)
        let timed = known.enumerated().flatMap { index, race in
            SessionKind.allCases.filter { kind in
                race.sessions.contains { $0.kind == kind && $0.time.start != nil }
                    || old?.timed.contains(SessionReference(year: year, race: race, kind: kind)) == true
            }.map { SessionReference(year: year, race: found[index].map { races[$0] } ?? race, kind: $0) }
        }
        return SeasonRecord(
            year: year, fetchedAt: now, races: races,
            dropped: known.indices.filter { found[$0] == nil }.map { known[$0] },
            // A race that is back is not cancelled any more, also if it goes missing again.
            cancelled: (old?.cancelled ?? []).filter { flagged in !races.contains { $0.event == flagged.event } },
            askedForCancellations: old?.askedForCancellations, timed: Set(timed))
    }

    /// The season to show: the API's races, then those that only an older list or the published calendar has.
    func season(published: [Race]) -> Season {
        let known = races + dropped
        let found = Race.matches(of: published, in: known)
        var result = known
        for (publishedIndex, index) in found {
            let race = known[index]
            let kinds = SessionKind.allCases.filter { kind in
                timed.contains(SessionReference(year: year, race: race, kind: kind))
            }
            result[index] = race.filled(from: published[publishedIndex], timed: Set(kinds))
        }
        result += published.indices.filter { found[$0] == nil }.map { published[$0] }
        for index in result.indices.dropFirst(races.count) {
            let race = result[index]
            // The circuit is proof only if no other race is run there: the published name can differ from the API's.
            let isOnlyRaceThere = result.count { $0.circuitName == race.circuitName } == 1
            let isCancelled = cancelled.contains { flagged in
                flagged.event == race.event || (isOnlyRaceThere && flagged.circuitName == race.circuitName)
            }
            result[index].status = isCancelled ? .cancelled : .notConfirmed
        }
        return Season(year: year, races: result, source: .api(fetchedAt), moves: moves)
    }
}
