import Foundation

/// A great race of another series, or pre-season testing: what to count down to in a week without a Grand Prix.
///
/// It is not a `Race`: standings, reminders and confirmations count on a season having only Grands Prix, and a session
/// there ends after two hours. The list is `Resources/big-races.json`, corrected by hand once a year.
public struct BigRace: Hashable, Sendable {
    public enum Length: Hashable, Sendable {
        /// It is run for exactly this long, so that each hour has a number.
        case hours(Int)
        /// It is run over a distance, and takes about this long.
        case about(hours: Int)
        /// Not one race, but something on each day until this one at the venue.
        case until(Day)
    }

    public let name: String
    /// For a place with room for a few letters.
    public let shortName: String
    public let locality: String
    public let country: String
    /// The venue's.
    public let timeZone: TimeZone
    /// Only the day, as long as the organiser has not published a time.
    public let start: SessionTime
    public let length: Length
    /// The organiser's page that gives the date, and the time if there is one.
    public let source: URL
    /// When somebody last read that page.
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
        case name, shortName, locality, country, timeZoneID, weekday, start, hours, aboutHours, lastDay, source, read
    }

    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// Throws if anything is missing or cannot be right: a wrong date is worse than none.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        func check(_ isRight: Bool, _ key: CodingKeys, _ problem: String) throws {
            guard isRight else {
                throw DecodingError.dataCorruptedError(forKey: key, in: values, debugDescription: problem)
            }
        }
        func text(_ key: CodingKeys) throws -> String {
            let text = try values.decode(String.self, forKey: key)
            try check(!text.isEmpty && text == text.trimmingCharacters(in: .whitespaces), key, "Empty, or with spaces")
            return text
        }

        name = try text(.name)
        shortName = try text(.shortName)
        locality = try text(.locality)
        country = try text(.country)
        guard let zone = TimeZone(identifier: try text(.timeZoneID)) else {
            throw DecodingError.dataCorruptedError(forKey: .timeZoneID, in: values, debugDescription: "Not a time zone")
        }
        timeZone = zone
        start = try values.decode(SessionTime.self, forKey: .start)
        let day = start.day(in: zone)
        // Said twice, so that a slip of one digit shows.
        try check(try text(.weekday) == Self.weekdays[day.weekday - 1], .weekday, "\(day) is another day of the week")

        let hours = try values.decodeIfPresent(Int.self, forKey: .hours)
        let aboutHours = try values.decodeIfPresent(Int.self, forKey: .aboutHours)
        let lastDay = try values.decodeIfPresent(Day.self, forKey: .lastDay)
        switch (hours, aboutHours, lastDay) {
        case (let hours?, nil, nil):
            try check(1...24 ~= hours, .hours, "Not from 1 to 24")
            length = .hours(hours)
        case (nil, let hours?, nil):
            try check(1...24 ~= hours, .aboutHours, "Not from 1 to 24")
            length = .about(hours: hours)
        case (nil, nil, let last?):
            try check(1...13 ~= last.days(since: day), .lastDay, "Not in the two weeks after the start")
            try check(start.start == nil, .start, "Several days have no one start time")
            length = .until(last)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .hours, in: values, debugDescription: "Give one of hours, aboutHours and lastDay")
        }

        source = try values.decode(URL.self, forKey: .source)
        try check(source.scheme == "https" && source.host() != nil, .source, "Not the address of a page")
        read = try values.decode(Day.self, forKey: .read)
        try check(0...400 ~= day.days(since: read), .read, "Not in the year before the race")
    }
}

extension BigRace {
    private struct List: Decodable {
        let races: [BigRace]
    }

    /// The list in the app, in date order. Once its last race is over, nothing more is shown.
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
