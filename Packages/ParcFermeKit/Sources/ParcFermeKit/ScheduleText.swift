import SwiftUI

extension Session {
    /// The time alone, such as "12:30 PM", or "TBC". It follows the device's 12 or 24 hour setting.
    func timeText(in timeZone: TimeZone) -> Text {
        guard let start = time.start else { return Text("TBC") }
        return Text(start, format: Date.FormatStyle(timeZone: timeZone).hour().minute())
    }

    /// The day, such as "Fri".
    func dayText(in timeZone: TimeZone) -> Text {
        dayText(Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated), in: timeZone)
    }

    /// The day in full, such as "Friday, March 12".
    func fullDayText(in timeZone: TimeZone) -> Text {
        dayText(Date.FormatStyle(timeZone: timeZone).weekday(.wide).month(.wide).day(), in: timeZone)
    }

    private func dayText(_ style: Date.FormatStyle, in timeZone: TimeZone) -> Text {
        Text(time.day(in: timeZone).noon(in: timeZone), format: style)
    }
}

extension ScheduledSession {
    /// Everything in one sentence, for VoiceOver.
    func description(in timeZone: TimeZone) -> Text {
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
    /// The town and the country, or the country alone.
    var placeAndCountry: String { place.map { "\($0), \(country)" } ?? country }

    /// What to say beside its name, if anything.
    var statusText: LocalizedStringResource? {
        switch status {
        case .scheduled: nil
        case .notConfirmed: "Not confirmed"
        case .cancelled: "Cancelled"
        }
    }
}
