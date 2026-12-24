import SwiftUI

extension Session {
    /// The time alone, such as "12:30 PM", or "TBC". It follows the device's 12 or 24 hour setting.
    public func timeText(in timeZone: TimeZone = .current) -> Text {
        guard let start = time.start else { return Text("TBC") }
        return Text(start, format: Date.FormatStyle(timeZone: timeZone).hour().minute())
    }

    /// The day, such as "Fri".
    func dayText(in timeZone: TimeZone) -> Text {
        dayText(Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated), in: timeZone)
    }

    /// The day in full, such as "Friday, March 12".
    public func fullDayText(in timeZone: TimeZone = .current) -> Text {
        dayText(Date.FormatStyle(timeZone: timeZone).weekday(.wide).month(.wide).day(), in: timeZone)
    }

    /// The start on the clocks at the track, such as "3:00 PM at the track", with the day if it is another one there.
    ///
    /// Nil if the clocks there show the same time, or if the start or the venue's time zone is not known.
    public func trackTimeText(
        at venue: TimeZone?, in timeZone: TimeZone = .current, locale: Locale = .current
    ) -> LocalizedStringResource? {
        guard let start = time.start, let venue, venue.secondsFromGMT(for: start) != timeZone.secondsFromGMT(for: start)
        else { return nil }
        let style = Date.FormatStyle(locale: locale, timeZone: venue).hour().minute()
        let isSameDay = Day(start, in: venue) == Day(start, in: timeZone)
        return "\(start.formatted(isSameDay ? style : style.weekday(.abbreviated))) at the track"
    }

    private func dayText(_ style: Date.FormatStyle, in timeZone: TimeZone) -> Text {
        Text(time.day(in: timeZone).noon(in: timeZone), format: style)
    }
}

extension ScheduledSession {
    /// Everything in one sentence, for VoiceOver.
    public func description(in timeZone: TimeZone = .current) -> Text {
        let day = session.fullDayText(in: timeZone)
        let time = session.time.start == nil ? Text("time to be confirmed") : session.timeText(in: timeZone)
        let text = Text("\(session.kind.name), \(day), \(time)")
        return switch state {
        case .over: Text("\(text), over")
        case .underWay: Text("\(text), under way")
        case .next: Text("\(text), next")
        case .later: text
        }
    }
}

extension Race {
    /// What to say beside its name, if anything.
    var statusText: LocalizedStringResource? {
        switch status {
        case .scheduled: nil
        case .notConfirmed: "Not confirmed"
        case .cancelled: "Cancelled"
        }
    }
}
