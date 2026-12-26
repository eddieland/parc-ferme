import Foundation

/// A great race of another series, or pre-season testing: what to count down to in a week without a Grand Prix.
///
/// It is not a `Race`: standings, reminders and confirmations count on a season having only Grands Prix, and a session
/// there ends after two hours. The list is `Resources/big-races.json`, corrected by hand once a year.
public struct BigRace: Hashable, Sendable {
    struct Coordinates: Hashable, Decodable, Sendable {
        let latitude: Double
        let longitude: Double
        let source: URL
    }

    public enum Length: Hashable, Sendable {
        /// It is run for exactly this long, so that each hour has a number.
        case hours(Int)
        /// It is run over a distance, and takes about this long.
        case about(hours: Int)
        /// Not one race, but something on each day until this one at the venue.
        case until(Day)
    }

    /// A championship that somebody can follow as a whole. It is saved and sent to the watch by this name.
    public enum Series: String, Decodable, Sendable {
        /// The World Endurance Championship.
        case wec
    }

    public let name: String
    /// For a place with room for a few letters.
    public let shortName: String
    /// The championship that it counts for, if somebody can follow that.
    public let series: Series?
    /// Whether it shows only to those who follow its series.
    public let isForFollowersOnly: Bool
    /// The organiser has cancelled it. It stays in the list, struck through, and nothing counts down to it.
    public let isCancelled: Bool
    public let locality: String
    public let country: String
    /// The venue's.
    public let timeZone: TimeZone
    let coordinates: Coordinates?
    /// Only the day, as long as the organiser has not published a time.
    public let start: SessionTime
    public let length: Length
    /// The organiser's pages that give the date, and the time if there is one. Usually it is one page.
    public let sources: [URL]
    /// When somebody last read them.
    public let read: Day

    /// The first day at the venue.
    public var day: Day { start.day(in: timeZone) }

    /// From its start until its end, as far as they are known. With only a day, that whole day at the venue.
    var span: DateInterval {
        let start = start.start ?? day.start(in: timeZone)
        let end =
            switch (length, self.start) {
            case (.until(let last), _): last.end(in: timeZone)
            case (.hours(let hours), .at), (.about(let hours), .at): start + Double(hours) * 3600
            case (_, .toBeConfirmed(let day)): day.end(in: timeZone)
            }
        return DateInterval(start: start, end: end)
    }

    /// Whether it will be run, and its start time is known and still to come.
    public func isAhead(at now: Date) -> Bool { !isCancelled && start.start.map { $0 > now } ?? false }

    public func isOver(at now: Date) -> Bool { span.end <= now }

    /// Whether it can be said to be running between its start and its end: not when only the day of a race is known.
    var hasKnownStart: Bool {
        if case .until = length { true } else { start.start != nil }
    }
}

extension BigRace: Identifiable {
    /// The same when its date or time is corrected within the year.
    public var id: String { "\(name), \(day.year)" }
}

extension BigRace: Decodable {
    private enum CodingKeys: CodingKey {
        case name, shortName, series, followersOnly, cancelled, locality, country, timeZoneID, weekday, date, time,
            hours, aboutHours, lastDay, sources, read, coordinates
    }

    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// Throws if anything is missing or cannot be right: a wrong date is worse than none.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.text(.name)
        shortName = try values.text(.shortName)
        series = try values.decodeIfPresent(Series.self, forKey: .series)
        isForFollowersOnly = try values.decodeIfPresent(Bool.self, forKey: .followersOnly) ?? false
        try values.check(!isForFollowersOnly || series != nil, .followersOnly, "Nobody can follow it without a series")
        isCancelled = try values.decodeIfPresent(Bool.self, forKey: .cancelled) ?? false
        locality = try values.text(.locality)
        country = try values.text(.country)
        let zone = try values.found(TimeZone(identifier: try values.text(.timeZoneID)), .timeZoneID, "Not a time zone")
        timeZone = zone

        let day = try values.decode(Day.self, forKey: .date)
        // Said twice, so that most slips in the date show.
        let weekday = try values.text(.weekday)
        try values.check(weekday == Self.weekdays[day.weekday - 1], .weekday, "\(day) is another day of the week")
        if values.contains(.time) {
            // As the organiser prints it, so that nobody has to work out the UTC time by hand.
            let date = day.date(at: try values.text(.time), in: zone)
            start = .at(try values.found(date, .time, "Not a time there on \(day)"))
        } else {
            start = .toBeConfirmed(day)
        }
        length = try Self.length(in: values, from: day)
        coordinates = try values.decodeIfPresent(Coordinates.self, forKey: .coordinates)
        if let coordinates {
            try values.check(
                (-90...90).contains(coordinates.latitude) && (-180...180).contains(coordinates.longitude)
                    && coordinates.source.scheme == "https" && coordinates.source.host() != nil,
                .coordinates, "Give latitude, longitude and their source")
        }

        sources = try values.decode([URL].self, forKey: .sources)
        let arePages = !sources.isEmpty && sources.allSatisfy { $0.scheme == "https" && $0.host() != nil }
        try values.check(arePages, .sources, "Not the addresses of pages")
        read = try values.decode(Day.self, forKey: .read)
        try values.check(0...400 ~= day.days(since: read), .read, "Not in the year before the race")
    }

    private static func length(in values: KeyedDecodingContainer<CodingKeys>, from day: Day) throws -> Length {
        let hours = try values.decodeIfPresent(Int.self, forKey: .hours)
        let aboutHours = try values.decodeIfPresent(Int.self, forKey: .aboutHours)
        let lastDay = try values.decodeIfPresent(Day.self, forKey: .lastDay)
        switch (hours, aboutHours, lastDay) {
        case (let hours?, nil, nil):
            try values.check(1...24 ~= hours, .hours, "Not from 1 to 24")
            return .hours(hours)
        case (nil, let hours?, nil):
            try values.check(1...24 ~= hours, .aboutHours, "Not from 1 to 24")
            return .about(hours: hours)
        case (nil, nil, let last?):
            try values.check(1...13 ~= last.days(since: day), .lastDay, "Not in the two weeks after the start")
            try values.check(!values.contains(.time), .time, "Several days have no one start time")
            return .until(last)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .hours, in: values, debugDescription: "Give one of hours, aboutHours and lastDay")
        }
    }
}

extension KeyedDecodingContainer {
    fileprivate func check(_ isRight: Bool, _ key: Key, _ problem: String) throws {
        guard isRight else { throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: problem) }
    }

    fileprivate func found<Value>(_ value: Value?, _ key: Key, _ problem: String) throws -> Value {
        guard let value else {
            throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: problem)
        }
        return value
    }

    /// A text with something in it.
    fileprivate func text(_ key: Key) throws -> String {
        let text = try decode(String.self, forKey: key)
        try check(!text.isEmpty && text == text.trimmingCharacters(in: .whitespaces), key, "Empty, or with spaces")
        return text
    }
}

extension BigRace {
    private struct List: Decodable {
        let races: [BigRace]
    }

    /// The list in the app, in date order, also with what only followers see: `BigRaceStore` has what may show. Once
    /// its last race is over, nothing more is shown.
    public static let bundled: [Self] = {
        guard let url = Bundle.module.url(forResource: "big-races", withExtension: "json") else {
            fatalError("The list of big races is missing")
        }
        do {
            return try list(from: Data(contentsOf: url))
        } catch {
            fatalError("The list of big races cannot be read: \(error)")
        }
    }()

    static func list(from data: Data) throws -> [Self] {
        try JSONDecoder().decode(List.self, from: data).races.sorted { $0.span.start < $1.span.start }
    }
}

extension BigRace.Series {
    /// Its races in the list in the app, in date order.
    public var races: [BigRace] { BigRace.bundled.filter { $0.series == self } }

    /// The organiser's page with the results, which this app does not have.
    public var results: URL {
        switch self {
        case .wec: URL(string: "https://www.fiawec.com/en/page/resultats-1")!
        }
    }
}
