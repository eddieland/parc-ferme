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
                let closest = free.filter { isSame(race, listed[$0]) }.min {
                    (race.distance(to: listed[$0]), $0) < (race.distance(to: listed[$1]), $1)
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
    func filled(from published: Race) -> Race {
        var race = self
        if circuitID == published.circuitID {
            race.timeZoneID = race.timeZoneID ?? published.timeZoneID
            race.note = race.note ?? published.note
        }
        // A published time still holds if the API has only the date and the date is the same, at the venue or in UTC:
        // the API's dates are in UTC, but it does not say so for a date without a time.
        race.sessions = sessions.map { session in
            guard case .toBeConfirmed(let day) = session.time,
                let known = published.sessions.first(where: { $0.kind == session.kind }),
                [published.timeZone ?? .gmt, .gmt].contains(where: { known.time.day(in: $0) == day })
            else { return session }
            return known
        }
        // The API can list the race alone before it has the rest of the weekend.
        if race.sessions.count == 1, race.raceTime == published.raceTime { race.sessions = published.sessions }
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
}

struct CancelledRace: Codable, Equatable {
    let name: String
    let circuitName: String

    func isSame(as race: Race) -> Bool {
        Race.event(name) == race.event || circuitName == race.circuitName
    }
}

extension SeasonRecord {
    /// The record after a new list from the API. Nothing is cancelled only because it is missing from the list.
    static func updated(_ old: SeasonRecord?, year: Int, races: [Race], at now: Date) -> SeasonRecord {
        let known = (old?.races ?? []) + (old?.dropped ?? [])
        let found = Race.matches(of: known, in: races)
        return SeasonRecord(
            year: year, fetchedAt: now, races: races,
            dropped: known.indices.filter { found[$0] == nil }.map { known[$0] },
            cancelled: old?.cancelled ?? [])
    }

    /// The season to show: the API's races, then those that only an older list or the published calendar has.
    func season(published: [Race]) -> Season {
        let known = races + dropped
        let found = Race.matches(of: published, in: known)
        var result = known
        for (publishedIndex, index) in found {
            result[index] = known[index].filled(from: published[publishedIndex])
        }
        result += published.indices.filter { found[$0] == nil }.map { published[$0] }
        for index in result.indices.dropFirst(races.count) {
            let race = result[index]
            result[index].status = cancelled.contains { $0.isSame(as: race) } ? .cancelled : .notConfirmed
        }
        return Season(year: year, races: result, source: .api(fetchedAt))
    }
}
