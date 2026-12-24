import Foundation

/// What the standings widgets and the app's standings screen show at one moment.
public struct StandingsOutlook: Equatable, Sendable {
    /// Which results the table counts.
    public struct Label: Equatable, Sendable {
        public let year: Int
        public let round: Int
        /// Whether the season is over and every result is in.
        public let isFinal: Bool
        /// Whether that round's Sprint is in, and its race is not.
        public var isAfterSprint = false
        /// Whether the table is invented, for the widget gallery.
        public var isExample = false
    }

    public struct Row: Equatable, Identifiable, Sendable {
        public let id: String
        /// Nil for a favourite that is not in this table: it has no result this season.
        public let position: Int?
        /// The family name, or the team's short name.
        public let name: String
        public let fullName: String
        /// The usual three letters, or the name where there are none.
        public let code: String
        /// A driver's teams this season, in the order of the first race for each. For a constructor, itself.
        public let teams: [Team]
        public let points: Double?
        /// How many points it is behind the leader: 0 for the leader, and for one with as many points.
        public let gap: Double?
        public var isFavourite = false
    }

    /// What the person has not asked to see yet. It holds nothing of the results themselves.
    public struct Cover: Equatable, Sendable {
        /// What one tap lifts. Empty if this device does not know.
        let sessions: Set<SessionReference>
        /// How many of them the API counts.
        let count: Int
        /// The last of them.
        let race: Race?
        let isSprint: Bool
        /// Not while the last of them may still be under way: its result would then come without a cover.
        public let canLift: Bool
    }

    public let now: Date
    public let championship: Championship
    /// Nil if there are no standings that may show.
    public let label: Label?
    /// When the API was last asked for them, or nil as above.
    public let fetchedAt: Date?
    /// Every row, in the table's order.
    public let rows: [Row]
    /// The next result that waits for a tap, or nil if everything on this device shows.
    public var cover: Cover?

    /// The rows for a place with room for this many: from the top, and the favourite last if it is further down.
    public func rows(limit: Int) -> [Row] {
        guard rows.count > limit else { return rows }
        guard let favourite = rows.dropFirst(limit).first(where: \.isFavourite) else {
            return Array(rows.prefix(limit))
        }
        return rows.prefix(max(0, limit - 1)) + [favourite]
    }
}

/// Someone or a team that can be a favourite.
public struct StandingsChoice: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

extension SeasonStore {
    /// What to show at this moment: the newest table that gives away no covered result. It never uses the network.
    ///
    /// The favourite is the ID of a row that always shows. A preview, in the widget gallery, has to show what the
    /// widget looks like: before the first fetch it takes invented ones.
    public func standings(
        _ championship: Championship, at now: Date, favourite: String? = nil, isPreview: Bool = false
    ) -> StandingsOutlook {
        let onDevice = standingsOnDevice(at: now)
        var known = onDevice.visible
        let isExample = known.isEmpty && isPreview
        let cover = isExample ? nil : onDevice.cover(at: now)
        if isExample {
            known = [StandingsRecord(standings: .sample(year: Day(now, in: .gmt).year), fetchedAt: now, changedAt: now)]
        }
        guard let record = known.first else {
            return StandingsOutlook(
                now: now, championship: championship, label: nil, fetchedAt: nil, rows: [], cover: cover)
        }
        var rows = record.standings.rows(championship)
        if let favourite {
            if let index = rows.firstIndex(where: { $0.id == favourite }) {
                rows[index].isFavourite = true
            } else if let old = known.flatMap({ $0.standings.rows(championship) }).first(where: { $0.id == favourite })
            {
                // Known from an earlier season, whose team and points say nothing about this one.
                rows.append(
                    StandingsOutlook.Row(
                        id: old.id, position: nil, name: old.name, fullName: old.fullName, code: old.code,
                        teams: championship == .constructors ? old.teams : [], points: nil, gap: nil,
                        isFavourite: true))
            }
        }
        return StandingsOutlook(
            now: now, championship: championship,
            label: StandingsOutlook.Label(
                year: record.standings.year, round: record.standings.round,
                isFinal: seasons(around: now).isFinal(record, at: now),
                isAfterSprint: !isExample && onDevice.endsWithSprint(record), isExample: isExample),
            fetchedAt: record.fetchedAt, rows: rows, cover: cover)
    }

    /// Everyone who can be chosen as a favourite, in the order of the latest table. Those of earlier seasons come
    /// after it, so that a choice made before the first race of a season keeps its name.
    ///
    /// The order gives a result away as well, so while every table is covered it is that of the alphabet.
    public func standingsChoices(_ championship: Championship, at now: Date) -> [StandingsChoice] {
        func choices(_ records: [StandingsRecord]) -> [StandingsChoice] {
            var seen: Set<String> = []
            return records.flatMap { $0.standings.rows(championship) }
                .filter { seen.insert($0.id).inserted }
                .map { StandingsChoice(id: $0.id, name: $0.fullName) }
        }
        let known = standingsOnDevice(at: now)
        return known.visible.isEmpty
            ? choices(known.records).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            : choices(known.visible)
    }
}

extension Standings {
    func rows(_ championship: Championship) -> [StandingsOutlook.Row] {
        switch championship {
        case .drivers:
            let most = drivers.map(\.points).max() ?? 0
            return drivers.map { driver in
                StandingsOutlook.Row(
                    id: driver.id, position: driver.position, name: driver.familyName,
                    fullName: "\(driver.givenName) \(driver.familyName)", code: driver.code ?? driver.familyName,
                    teams: driver.teams, points: driver.points, gap: most - driver.points)
            }
        case .constructors:
            let most = constructors.map(\.points).max() ?? 0
            return constructors.map { standing in
                StandingsOutlook.Row(
                    id: standing.team.id, position: standing.position, name: standing.team.shortName,
                    fullName: standing.team.shortName, code: standing.team.code, teams: [standing.team],
                    points: standing.points, gap: most - standing.points)
            }
        }
    }
}

extension Team {
    /// "Haas" for the API's "Haas F1 Team".
    public var shortName: String {
        let short = name.replacing(/\ (F1|Formula 1|Formula One)( Team)?$/, with: "")
        return short.isEmpty ? name : short
    }

    /// For places too narrow for a name. The API has none, so a team that is not known here gets its name.
    var code: String { Self.codes[id] ?? shortName }

    private static let codes = [
        "alpine": "ALP", "aston_martin": "AMR", "audi": "AUD", "cadillac": "CAD", "ferrari": "FER", "haas": "HAA",
        "mclaren": "MCL", "mercedes": "MER", "rb": "RB", "red_bull": "RBR", "williams": "WIL",
    ]
}
