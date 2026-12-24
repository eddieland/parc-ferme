import SwiftUI

extension Session {
    /// The time alone, such as "12:30 PM", or "TBC". It follows the device's 12 or 24 hour setting. One that the person
    /// has set comes after a pencil.
    func timeText(in timeZone: TimeZone) -> Text { marked(plainTimeText(in: timeZone)) }

    private func plainTimeText(in timeZone: TimeZone) -> Text {
        guard let start = time.start else { return Text("TBC") }
        return Text(start, format: Date.FormatStyle(timeZone: timeZone).hour().minute())
    }

    /// This text, after a pencil if the start is the person's own and not the official one.
    func marked(_ text: Text) -> Text { own == nil ? text : Text("\(Image(systemName: "pencil")) \(text)") }

    /// The same for VoiceOver.
    func spoken(_ text: Text) -> Text { own == nil ? text : Text("\(text), your own time") }

    func spokenTimeText(in timeZone: TimeZone) -> Text { spoken(plainTimeText(in: timeZone)) }

    /// The time that it had before, struck through, with the day if that was another one. Without room it is the time
    /// or the day alone. A week or more away it is always the date, because the weekday could be the same.
    func oldTimeText(_ old: Date, in timeZone: TimeZone, isCompact: Bool = false, font: Font? = nil) -> Text {
        let style = Date.FormatStyle(timeZone: timeZone)
        let format =
            switch abs(Day(old, in: timeZone).days(since: time.day(in: timeZone))) {
            case 0: style.hour().minute()
            case 1..<7 where isCompact: style.weekday(.abbreviated)
            case 1..<7: style.weekday(.abbreviated).hour().minute()
            default: style.month(.abbreviated).day()
            }
        let text = Text(old, format: format)
        // Without a font of its own it has that of the text around it: `font(nil)` would be the default one.
        return (font.map { text.font($0) } ?? text).strikethrough().fontWeight(.regular)
    }

    /// The same for VoiceOver, with the full date if it was another day.
    func spokenOldTime(_ old: Date, in timeZone: TimeZone) -> Text {
        let style = Date.FormatStyle(timeZone: timeZone).hour().minute()
        let isSameDay = Day(old, in: timeZone) == time.day(in: timeZone)
        return Text(old, format: isSameDay ? style : style.weekday(.wide).month(.wide).day())
    }

    /// The day, such as "Fri".
    func dayText(in timeZone: TimeZone) -> Text {
        dayText(Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated), in: timeZone)
    }

    /// The day with its date, such as "Fri, Mar 12".
    func dateText(in timeZone: TimeZone) -> Text {
        dayText(Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated).month(.abbreviated).day(), in: timeZone)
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

extension OwnStart {
    /// The official start that it stands in for. Beside the person's own it has its day only if that is another one.
    public func officialText(in timeZone: TimeZone = .current, beside session: Session? = nil) -> Text {
        guard let official else { return Text("not known") }
        let style = Date.FormatStyle(timeZone: timeZone).hour().minute()
        let isSameDay = Day(official, in: timeZone) == session?.time.day(in: timeZone)
        return Text(official, format: isSameDay ? style : style.weekday(.abbreviated).month(.abbreviated).day())
    }
}

extension ScheduledSession {
    /// The time alone, after the old one if it has moved, which can be shorter and have a font of its own.
    public func timeText(
        in timeZone: TimeZone = .current, isCompact: Bool = false, oldFont: Font? = nil
    ) -> Text {
        let time = session.timeText(in: timeZone)
        guard let movedFrom else { return time }
        return Text("\(session.oldTimeText(movedFrom, in: timeZone, isCompact: isCompact, font: oldFont)) \(time)")
    }

    /// Everything in one sentence, for VoiceOver.
    public func description(in timeZone: TimeZone = .current) -> Text {
        let day = session.fullDayText(in: timeZone)
        let time = session.time.start == nil ? Text("time to be confirmed") : session.spokenTimeText(in: timeZone)
        let plain = Text("\(session.kind.name), \(day), \(time)")
        let text = movedFrom.map { Text("\(plain), moved from \(session.spokenOldTime($0, in: timeZone))") } ?? plain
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
