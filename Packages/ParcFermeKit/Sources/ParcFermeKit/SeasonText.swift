import Foundation

extension Race {
    /// The weekend's dates, such as "Mar 12 – 14", in the given time zone where the times are known.
    public func dateText(in timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        guard let days = days(in: timeZone) else { return "TBC" }
        let style = Date.IntervalFormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day()
        // Noon to noon: an interval that ends at midnight would not count its last day.
        return style.format(days.lowerBound.noon(in: timeZone)..<days.upperBound.noon(in: timeZone))
    }

    /// When the race starts, such as "Sun 11:00 AM", or its day and "TBC".
    public func raceTimeText(in timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        guard let raceTime else { return "TBC" }
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.abbreviated)
        if let start = raceTime.start {
            style = style.hour().minute()
            return start.formatted(style)
        }
        return "\(raceTime.day(in: timeZone).noon(in: timeZone).formatted(style)) TBC"
    }
}
