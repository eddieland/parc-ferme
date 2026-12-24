import Foundation

/// The hours someone is normally awake, as times on the clock wherever they are.
public struct WakingHours: Hashable, Codable, Sendable {
    /// Minutes after midnight, so 8 am is 480. If `end` is the smaller one, the hours cross midnight. If they are
    /// equal, every hour counts as awake.
    public var start: Int
    public var end: Int

    public init(start: Int = 8 * 60, end: Int = 23 * 60) {
        self.start = start
        self.end = end
    }

    /// Whether someone is awake at this moment. The first minute counts, the last one does not.
    func contains(_ date: Date, in timeZone: TimeZone) -> Bool {
        let calendar = Calendar.gregorian(in: timeZone)
        let now = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        guard start != end else { return true }
        return start < end ? (start..<end).contains(now) : now >= start || now < end
    }

    /// The next time these hours begin, at or after this moment.
    func nextStart(from date: Date, in timeZone: TimeZone) -> Date? {
        // The search leaves out the moment it starts from. A time that the clocks skip counts as the first one after.
        Calendar.gregorian(in: timeZone).nextDate(
            after: date.addingTimeInterval(-1), matching: Self.clock(start), matchingPolicy: .nextTime)
    }

    /// This moment if someone is awake then, or else when they get up.
    func firstAwake(from date: Date, in timeZone: TimeZone) -> Date? {
        contains(date, in: timeZone) ? date : nextStart(from: date, in: timeZone)
    }

    /// The last time these hours ended, at or before this moment: when someone went to bed.
    func lastEnd(before date: Date, in timeZone: TimeZone) -> Date? {
        Calendar.gregorian(in: timeZone).nextDate(
            after: date.addingTimeInterval(1), matching: Self.clock(end), matchingPolicy: .nextTime,
            direction: .backward)
    }

    private static func clock(_ minutes: Int) -> DateComponents {
        DateComponents(hour: minutes / 60, minute: minutes % 60, second: 0)
    }
}
