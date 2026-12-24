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

    /// When the session starts for the viewer, such as "Tomorrow, 12:30 PM". A start that has moved comes after the old
    /// one, struck through.
    ///
    /// The time is formatted when it is drawn, so that it follows the device's 12 or 24 hour setting.
    var when: Text? { when(isShort: false) }

    /// Short is "Fri" for "Tomorrow" and for "Fri, Mar 12", but only beside an old time.
    fileprivate func when(isShort: Bool) -> Text? {
        guard let session else { return nil }
        let old = movedFrom.map { session.session.oldTimeText($0, in: timeZone) }
        let date = Text(
            session.session.time.day(in: timeZone).noon(in: timeZone),
            format: isShort && movedFrom != nil
                ? style.weekday(.abbreviated) : style.weekday(.abbreviated).month(.abbreviated).day())
        guard let start = session.start else {
            // Not twice, when "Time TBC" is the largest text.
            let isInHeadline = countdown == nil && session.race.status == .scheduled
            return whenUnknown(on: date, old: old, saysSo: !isInHeadline)
        }
        let new = Text(start, format: style.hour().minute())
        let time = old.map { Text("\($0) \(new)") } ?? new
        if case .underWay = content { return Text("Started \(new)") }
        return switch nearDay {
        case .today: Text("Today, \(time)")
        case .tomorrow where !isShort || old == nil: Text("Tomorrow, \(time)")
        case .tomorrow,
            nil where old != nil:
            Text("\(date), \(time)")
        case nil: Text(start, format: style.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        }
    }

    private func whenUnknown(on date: Text, old: Text?, saysSo: Bool) -> Text {
        switch (old, saysSo) {
        case (let old?, true): Text("\(date), \(old) time TBC")
        case (let old?, false): Text("\(date), \(old)")
        case (nil, true): Text("\(date), time TBC")
        case (nil, false): date
        }
    }

    /// The same for VoiceOver, which does not say that a text is struck through.
    var spokenWhen: Text? {
        guard let movedFrom, let session else { return when }
        var outlook = self
        outlook.hidesMove = true
        return outlook.when.map { Text("\($0), moved from \(session.session.oldTime(movedFrom, in: timeZone))") }
    }

    fileprivate var movedFrom: Date? {
        guard !hidesMove, case .next(let next) = content else { return nil }
        return movedFrom(next.session)
    }

    /// When the calendar was last checked, on the day of the session: that is when a start moves at short notice.
    var checkOfToday: Text? {
        guard let session, session.session.time.day(in: timeZone) == Day(now, in: timeZone) else { return nil }
        return lastCheck
    }

    /// The same with a tick for the word, for a line that has no room for it.
    var briefCheckOfToday: Text? {
        guard checkOfToday != nil else { return nil }
        guard case .api(let date) = source, Day(date, in: timeZone) == Day(now, in: timeZone) else {
            return checkOfToday
        }
        return Text("\(Image(systemName: "checkmark")) \(date, format: style.hour().minute())")
    }

    /// When the calendar was last checked, such as "Checked 9:10 AM". Nil if nobody knows.
    public var lastCheck: Text? {
        switch source {
        case nil: return nil
        case .bundled: return Text("Not checked yet")
        case .api(let date):
            let days = Day(now, in: timeZone).days(since: Day(date, in: timeZone))
            let time = style.hour().minute()
            // A weekday alone says enough for a week.
            return switch days {
            case 0: Text("Checked \(date, format: time)")
            case 1..<7: Text("Checked \(date, format: time.weekday(.abbreviated))")
            default: Text("Checked \(date, format: time.month(.abbreviated).day())")
            }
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

/// When the session starts, with what VoiceOver says instead if it has moved.
struct WhenText: View {
    let outlook: SessionOutlook
    var isNarrow = false

    var body: some View {
        if let when = outlook.when, let spoken = outlook.spokenWhen {
            if outlook.movedFrom != nil, let short = outlook.when(isShort: true) {
                // Beside an old time, less of the day before the text gets too small.
                ViewThatFits(in: .horizontal) {
                    when
                    short
                    if isNarrow { short.font(.caption2) }
                }
                .accessibilityElement()
                .accessibilityLabel(spoken)
            } else {
                when.accessibilityLabel(spoken)
            }
        }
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

    /// "Emilia-Romagna", for places too narrow for more.
    var nameAlone: String { name.replacingOccurrences(of: " Grand Prix", with: "") }

    /// The town, unless the race is named after it, as in "Miami Grand Prix".
    var place: String? {
        name.localizedStandardContains(locality) ? nil : locality
    }

    /// Opens the app at this race. Only a widget can use it: the app registers no scheme.
    public var link: URL {
        URL(string: "race:")!.appending(queryItems: [URLQueryItem(name: "id", value: id)])
    }

    /// The race's `id` in such a link.
    public static func id(in link: URL) -> String? {
        guard link.scheme == "race" else { return nil }
        return URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
    }
}
