import Foundation

/// A calendar date with no time and no time zone, written `2027-03-14`.
public struct Day: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Returns nil unless the text is a real date in exactly this form.
    public init?(_ text: String) {
        guard let match = text.wholeMatch(of: /(\d{4})-(\d{2})-(\d{2})/),
            let year = Int(match.1), let month = Int(match.2), let day = Int(match.3),
            DateComponents(calendar: .gregorian(in: .gmt), year: year, month: month, day: day).isValidDate
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// The date on the wall at this moment, in this time zone.
    public init(_ date: Date, in timeZone: TimeZone) {
        let calendar = Calendar.gregorian(in: timeZone)
        year = calendar.component(.year, from: date)
        month = calendar.component(.month, from: date)
        day = calendar.component(.day, from: date)
    }

    /// A moment that is always on this day: midnight can be missing where the clocks go forward.
    public func noon(in timeZone: TimeZone) -> Date {
        let noon = DateComponents(year: year, month: month, day: day, hour: 12)
        guard let date = Calendar.gregorian(in: timeZone).date(from: noon) else {
            preconditionFailure("\(self) has no noon in \(timeZone.identifier)")
        }
        return date
    }

    /// The moment at which the clocks there show this time, such as `13:40`. Nil if they never do on this day.
    func date(at time: String, in timeZone: TimeZone) -> Date? {
        guard let match = time.wholeMatch(of: /(\d{2}):(\d{2})/), let hour = Int(match.1), let minute = Int(match.2)
        else { return nil }
        let parts = DateComponents(
            calendar: .gregorian(in: timeZone), year: year, month: month, day: day, hour: hour, minute: minute)
        return parts.isValidDate ? parts.date : nil
    }

    public func start(in timeZone: TimeZone) -> Date {
        Calendar.gregorian(in: timeZone).startOfDay(for: noon(in: timeZone))
    }

    public func end(in timeZone: TimeZone) -> Date {
        guard let day = Calendar.gregorian(in: timeZone).dateInterval(of: .day, for: noon(in: timeZone)) else {
            preconditionFailure("\(self) has no end in \(timeZone.identifier)")
        }
        return day.end
    }

    // Every day in GMT has 24 hours.

    func adding(days: Int) -> Self {
        Self(noon(in: .gmt) + Double(days) * 86400, in: .gmt)
    }

    func days(since other: Self) -> Int {
        Int(noon(in: .gmt).timeIntervalSince(other.noon(in: .gmt)) / 86400)
    }

    /// From 1 for Sunday to 7 for Saturday.
    var weekday: Int { Calendar.gregorian(in: .gmt).component(.weekday, from: noon(in: .gmt)) }

    /// The Monday of its week. A race weekend belongs to one such week, wherever the viewer's own week starts.
    var monday: Self { adding(days: -((weekday + 5) % 7)) }

    public static func < (a: Self, b: Self) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

extension Day: CustomStringConvertible {
    public var description: String { "\(padded(year, to: 4))-\(padded(month, to: 2))-\(padded(day, to: 2))" }

    private func padded(_ number: Int, to width: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}

extension Day: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = Day(text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(text)")
        }
        self = day
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

extension Calendar {
    static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
