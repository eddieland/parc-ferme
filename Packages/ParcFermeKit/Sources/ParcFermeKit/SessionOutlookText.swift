import SwiftUI

extension SessionOutlook {
    /// The line that says what this is about, such as "Practice 1".
    var title: LocalizedStringResource {
        switch content {
        case .next(let next), .underWay(let next): next.session.kind.name
        case .seasonOver: "Season over"
        }
    }

    /// The same for VoiceOver where only a countdown follows, which has no room for the pencil.
    var spokenTitle: Text { session?.session.spoken(Text(title)) ?? Text(title) }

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

    /// How much to say about a start that has moved.
    enum WhenLength: CaseIterable {
        case full
        /// "Fri" for "Tomorrow" or "Fri, Mar 12", and no "Today".
        case shortDay
        /// Of the old start only what is different: the time, or the day.
        case compact
        /// Nothing about the old start.
        case newOnly
    }

    /// When the session starts for the viewer, such as "Tomorrow, 12:30 PM". A start that has moved comes after the old
    /// one, struck through.
    ///
    /// The time is formatted when it is drawn, so that it follows the device's 12 or 24 hour setting.
    var when: Text? { when(.full) }

    func when(_ length: WhenLength, marksOwn: Bool = true) -> Text? {
        guard let session else { return nil }
        guard let start = session.start else { return whenUnknown(session, length) }
        let time = marksOwn ? session.session.timeText(in: timeZone) : Text(start, format: style.hour().minute())
        if case .underWay = content { return Text("Started \(time)") }
        if let movedFrom, let text = whenMoved(session, from: movedFrom, to: time, length) { return text }
        return switch nearDay {
        case .today: Text("Today, \(time)")
        case .tomorrow: Text("Tomorrow, \(time)")
        case nil where session.session.own != nil: Text("\(session.session.dateText(in: timeZone)), \(time)")
        case nil: Text(start, format: style.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        }
    }

    /// Nil if nothing should be said about the old start.
    private func whenMoved(_ session: NextSession, from old: Date, to time: Text, _ length: WhenLength) -> Text? {
        let oldTime = session.session.oldTimeText(old, in: timeZone, isCompact: length == .compact)
        let weekday = session.session.dayText(in: timeZone)
        switch length {
        case .full:
            return Text("\(fullDay(of: session)), \(oldTime) \(time)")
        case .shortDay:
            // The running clock says that it is today.
            if nearDay == .today, countdown != nil { return Text("\(oldTime) \(time)") }
            return isWeekdayEnough ? Text("\(weekday), \(oldTime) \(time)") : nil
        case .compact:
            guard countdown != nil else { return nil }
            let isSameDay = Day(old, in: timeZone) == session.session.time.day(in: timeZone)
            return isSameDay ? Text("\(oldTime) \(time)") : Text("\(oldTime) \(weekday) \(time)")
        case .newOnly:
            return nil
        }
    }

    private func whenUnknown(_ session: NextSession, _ length: WhenLength) -> Text {
        let day =
            length == .full || length == .newOnly || !isWeekdayEnough
            ? session.session.dateText(in: timeZone) : session.session.dayText(in: timeZone)
        // Not twice, when "Time TBC" is the largest text.
        let isInHeadline = countdown == nil && session.race.status == .scheduled
        guard length != .newOnly, let movedFrom else { return isInHeadline ? day : Text("\(day), time TBC") }
        let old = session.session.oldTimeText(movedFrom, in: timeZone, isCompact: length == .compact)
        return isInHeadline ? Text("\(day), \(old)") : Text("\(day), \(old) time TBC")
    }

    private func fullDay(of session: NextSession) -> Text {
        switch nearDay {
        case .today: Text("Today")
        case .tomorrow: Text("Tomorrow")
        case nil: session.session.dateText(in: timeZone)
        }
    }

    /// Whether a weekday alone cannot be taken for another week: the days are counted, or it is one of the next six.
    private var isWeekdayEnough: Bool {
        guard let session else { return false }
        let days = session.session.time.day(in: timeZone).days(since: Day(now, in: timeZone))
        return countdown != nil || (0..<7).contains(days)
    }

    /// The same for VoiceOver, which does not say that a text is struck through.
    var spokenWhen: Text? {
        guard let session else { return when }
        guard let movedFrom else { return when(.full, marksOwn: false).map(session.session.spoken) }
        let old = session.session.spokenOldTime(movedFrom, in: timeZone)
        return when(.newOnly).map { Text("\($0), moved from \(old)") }
    }

    fileprivate var movedFrom: Date? {
        guard case .next(let next) = content else { return nil }
        return movedFrom(next.session)
    }

    /// When the calendar was last checked, on the day of the session: that is when a start moves at short notice.
    var checkOfToday: Text? {
        guard let session, session.session.time.day(in: timeZone) == Day(now, in: timeZone) else { return nil }
        return lastCheck
    }

    /// The same with a tick for the word, for a line that has no room for it. Nil if the calendar was not checked.
    var briefCheckOfToday: Text? {
        guard checkOfToday != nil, case .api(let date) = source else { return nil }
        let format =
            switch Day(now, in: timeZone).days(since: Day(date, in: timeZone)) {
            case 0: style.hour().minute()
            case 1..<7: style.weekday(.abbreviated)
            default: style.month(.abbreviated).day()
            }
        return Text("\(Image(systemName: "checkmark")) \(date, format: format)")
    }

    /// When the calendar was last checked, such as "Checked 9:10 AM". Nil if nobody knows.
    public var lastCheck: Text? {
        switch source {
        case nil: return nil
        case .bundled: return Text("Not checked yet")
        case .api(let date):
            let days = Day(now, in: timeZone).days(since: Day(date, in: timeZone))
            let time = style.hour().minute()
            // A weekday says enough for a week. After that the time of day says nothing any more.
            return switch days {
            case 0: Text("Checked \(date, format: time)")
            case 1..<7: Text("Checked \(date, format: time.weekday(.abbreviated))")
            default: Text("Checked \(date, format: style.month(.abbreviated).day())")
            }
        }
    }

    /// The start as a time alone, once the day needs no saying.
    var startTime: Text? {
        guard let session = session?.session, session.time.start != nil, nearDay != nil || isUnderWay else {
            return nil
        }
        return session.timeText(in: timeZone)
    }

    var spokenStartTime: Text? { startTime == nil ? nil : session?.session.spokenTimeText(in: timeZone) }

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

    /// Whether a session is on now.
    public var isUnderWay: Bool {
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
            if outlook.movedFrom != nil {
                // Less of the old start, before the text gets too small.
                ViewThatFits(in: .horizontal) {
                    when
                    outlook.when(.shortDay)
                    outlook.when(.compact)
                    if isNarrow { outlook.when(.compact)?.font(.caption2) }
                    outlook.when(.newOnly)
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
