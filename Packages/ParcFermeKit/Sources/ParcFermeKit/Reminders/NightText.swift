import Foundation

extension Date {
    /// The day and time in words that cannot be taken for another night: "Saturday night, at 1:00 AM on Sunday,
    /// April 4". From 5 in the morning on it is "Sunday, April 4, at 6:00 AM".
    public func nightText(in timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        let style = FormatStyle(locale: locale, timeZone: timeZone)
        let time = formatted(style.hour().minute())
        let day = formatted(style.weekday(.wide).month(.wide).day())
        guard Calendar.gregorian(in: timeZone).component(.hour, from: self) < 5 else { return "\(day), at \(time)" }
        // Six hours earlier is the evening before, also in a night when the clocks change.
        let evening = addingTimeInterval(-6 * 3600).formatted(style.weekday(.wide))
        return "\(evening) night, at \(time) on \(day)"
    }

    /// The time an alarm rings, such as "12:45 AM". It has the day too if that is not the day of the session.
    public func ringText(before start: Date, in timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        let style = FormatStyle(locale: locale, timeZone: timeZone)
        let time = formatted(style.hour().minute())
        guard Day(self, in: timeZone) != Day(start, in: timeZone) else { return time }
        return "\(time) on \(formatted(style.weekday(.wide)))"
    }
}
