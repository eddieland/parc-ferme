import SwiftUI

extension SessionOutlook {
    /// The line that says what this is about, such as "Practice 1".
    var title: LocalizedStringResource {
        switch content {
        case .next(let next), .underWay(let next): next.session.kind.name
        case .seasonOver: "Season over"
        }
    }

    /// The largest text: the countdown, which the system keeps up to date, or the words that take its place.
    var headline: Text { headline(short: false) }

    /// Short is "26 hours" instead of "26 hours, 12 minutes", and no words that repeat what is beside them.
    func headline(short: Bool) -> Text {
        if let countdown { return countdown.text(in: timeZone, short: short) }
        return switch content {
        case .next(let next): Text(short ? "TBC" : next.race.status == .notConfirmed ? "Not confirmed" : "Time TBC")
        case .underWay: Text(short ? "Now" : "Under way")
        case .seasonOver(let year): Text("No \(String(year)) dates yet")
        }
    }

    /// When the session starts for the viewer, such as "Tomorrow, 12:30 PM".
    ///
    /// The time is formatted when it is drawn, so that it follows the device's 12 or 24 hour setting.
    var when: Text? {
        guard let session else { return nil }
        guard let start = session.start else {
            let day = session.session.time.day(in: timeZone).noon(in: timeZone)
            let date = Text(day, format: style.weekday(.abbreviated).month(.abbreviated).day())
            // Not twice, when "Time TBC" is the largest text.
            return countdown == nil && session.race.status == .scheduled ? date : Text("\(date), time TBC")
        }
        let time = Text(start, format: style.hour().minute())
        if case .underWay = content { return Text("Started \(time)") }
        return switch nearDay {
        case .today: Text("Today, \(time)")
        case .tomorrow: Text("Tomorrow, \(time)")
        case nil: Text(start, format: style.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        }
    }

    /// The start as a time alone, once the day needs no saying.
    var startTime: Text? {
        guard let start = session?.start, nearDay != nil || isUnderWay else { return nil }
        return Text(start, format: style.hour().minute())
    }

    /// The headline in one unit, such as "26h", for the round complication.
    var briefHeadline: Text {
        briefCountdown?.text(in: timeZone, short: true) ?? headline(short: true)
    }

    /// The countdown without seconds, also on the day.
    var briefCountdown: Countdown? {
        if case .clock(let start) = countdown { .hoursAndMinutes(to: start) } else { countdown }
    }

    /// The headline where a watch bends the text: in the corner's label and in a line around the dial. A
    /// `Text(.currentDate, format:)` is not drawn there.
    ///
    /// It takes a timer, which the system moves. The days are plain text, right until midnight: see
    /// `SeasonStore.dailyUpNexts(from:bigRaces:in:limit:)`.
    var curvedHeadline: Text {
        switch countdown {
        case .days(let day): Text(verbatim: Self.Countdown.days(to: day).shortText(at: now, in: timeZone))
        case .hoursAndMinutes(let start), .clock(let start):
            Text(timerInterval: min(now, start)...start, countsDown: true)
        case nil: headline(short: true)
        }
    }

    var isUnderWay: Bool {
        if case .underWay = content { true } else { false }
    }

    private var style: Date.FormatStyle {
        Date.FormatStyle(timeZone: timeZone)
    }
}

extension SessionOutlook.Countdown {
    func text(in timeZone: TimeZone, short: Bool = false) -> Text {
        switch self {
        case .days(let day): Text(.currentDate, format: Self.daysLeft(to: day, in: timeZone))
        case .hoursAndMinutes(let start): Text(.currentDate, format: Self.hoursLeft(to: start, short: short))
        case .clock(let start): Text(.currentDate, format: Self.clock(to: start))
        }
    }

    /// The longest that the short text gets from a moment on.
    func longestShortText(from now: Date, in timeZone: TimeZone) -> String {
        let text = shortText(at: now, in: timeZone)
        guard case .hoursAndMinutes(let start) = self else { return text }
        // "24 hours" ends as "59 minutes".
        let minutes = shortText(at: max(now, start - 59 * 60), in: timeZone)
        return minutes.count > text.count ? minutes : text
    }

    /// The short text as it is at a moment.
    func shortText(at now: Date, in timeZone: TimeZone) -> String {
        switch self {
        case .days(let day): String(Self.daysLeft(to: day, in: timeZone).format(now).characters)
        case .hoursAndMinutes(let start): String(Self.hoursLeft(to: start, short: true).format(now).characters)
        case .clock(let start): String(Self.clock(to: start).format(now).characters)
        }
    }

    private static func hoursLeft(to start: Date, short: Bool) -> SystemFormatStyle.DateOffset {
        .offset(to: start, allowedFields: [.hour, .minute], maxFieldCount: short ? 1 : 2, sign: .never)
    }

    private static func clock(to start: Date) -> SystemFormatStyle.Timer {
        .timer(countingDownIn: start - 2 * 86400..<start)
    }

    /// To the last second of that day, so that the number drops at midnight, as days do on a calendar.
    static func daysLeft(to day: Day, in timeZone: TimeZone) -> SystemFormatStyle.DateOffset {
        SystemFormatStyle.DateOffset(
            to: day.end(in: timeZone) - 1, allowedFields: [.day], maxFieldCount: 1, sign: .never
        ).calendar(.gregorian(in: timeZone))
    }
}

extension Race {
    /// "Bahrain GP": the name for where there is little room.
    public var shortName: String { name.replacingOccurrences(of: "Grand Prix", with: "GP") }

    /// The town, unless the race is named after it, as in "Miami Grand Prix".
    var place: String? {
        name.localizedStandardContains(locality) ? nil : locality
    }

    /// Opens the app at this race. Only a widget can use it: the app registers no scheme.
    public var link: URL {
        URL(string: "race:")!.with(id: id)
    }

    /// The race's `id` in such a link.
    public static func id(in link: URL) -> String? {
        link.raceID(scheme: "race")
    }
}

extension BigRace {
    /// Opens this race in the app, as the link of a widget.
    public var link: URL { URL(string: "big-race:")!.with(id: id) }

    /// The race's `id` in such a link.
    public static func id(in link: URL) -> String? {
        link.raceID(scheme: "big-race")
    }
}

extension UpNext {
    /// Opens what leads. None between two seasons.
    public var link: URL? { bigRace?.race.link ?? session.session?.race.link }
}

extension URL {
    fileprivate func with(id: String) -> Self {
        appending(queryItems: [URLQueryItem(name: "id", value: id)])
    }

    fileprivate func raceID(scheme: String) -> String? {
        guard self.scheme == scheme else { return nil }
        return URLComponents(url: self, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
    }
}
