import SwiftUI

extension BigRaceOutlook.Progress {
    /// Such as "Hour 9 of 24", or short "9/24".
    func text(short: Bool) -> LocalizedStringResource {
        switch self {
        case .hour(let hour, let count): short ? "\(hour)/\(count)" : "Hour \(hour) of \(count)"
        case .day(let day, let count): short ? "Day \(day)" : "Day \(day) of \(count)"
        case .unknown: short ? "Now" : "Under way"
        }
    }
}

extension BigRaceOutlook {
    /// The largest text: the countdown, how far the race is, or without a start time the day it is run.
    ///
    /// Short is "26 hours" instead of "26 hours, 12 minutes", "9/24" and "Sun".
    func headline(short: Bool) -> Text {
        if let countdown { return countdown.text(in: timeZone, short: short) }
        if let progress { return Text(progress.text(short: short)) }
        return dayText(style.weekday(short ? .abbreviated : .wide))
    }

    /// The same in full.
    public var headline: Text { headline(short: false) }

    /// In one unit, for the round complication.
    var briefHeadline: Text {
        // Without seconds, also on the day.
        if case .clock(let start) = countdown {
            SessionOutlook.Countdown.hoursAndMinutes(to: start).text(in: timeZone, short: true)
        } else {
            headline(short: true)
        }
    }

    /// Where a watch bends the text: see `SessionOutlook.curvedHeadline`.
    var curvedHeadline: Text {
        switch countdown {
        case .days(let day): Text(verbatim: SessionOutlook.Countdown.days(to: day).shortText(at: now, in: timeZone))
        case .hoursAndMinutes(let start), .clock(let start):
            Text(timerInterval: min(now, start)...start, countsDown: true)
        case nil: headline
        }
    }

    /// When it starts for the viewer, such as "Sat, Jun 12, 4:00 PM", or how long it goes on.
    ///
    /// The time is formatted when it is drawn, so that it follows the device's 12 or 24 hour setting.
    public var when: Text {
        let date = style.month(.abbreviated).day()
        let dateAndDay = date.weekday(.abbreviated)
        guard let start = race.start.start else {
            guard case .until(let last) = race.length else { return venueDay(countdown == nil ? date : dateAndDay) }
            let end = Text(last.noon(in: timeZone), format: dateAndDay)
            return progress == nil
                ? Text("\(dayText(date)) to \(Text(last.noon(in: timeZone), format: date))")
                : Text("Until \(end)")
        }
        let time = style.hour().minute()
        return switch (progress, countdown) {
        // The hours are counted from the start, so the end is known too.
        case (.hour, _): Text("Until \(Text(race.span.end, format: time.weekday(.abbreviated)))")
        case (_?, _): Text("Started \(Text(start, format: time))")
        case (nil, .hoursAndMinutes): Text("Tomorrow, \(Text(start, format: time))")
        case (nil, .clock): Text("Today, \(Text(start, format: time))")
        case (nil, _): Text(start, format: dateAndDay.hour().minute())
        }
    }

    /// The same beside a `PosterDate`: see `BigRace.whenBesideDate(in:)`.
    public var whenBesideDate: Text {
        if case .until = race.length { return when }
        return switch (progress, countdown) {
        case (nil, .days), (nil, nil): race.whenBesideDate(in: timeZone)
        // Such as "Tomorrow, 1:40 PM": no date.
        default: when
        }
    }

    /// When it is beside a Grand Prix, such as "Also on Sunday, 4:30 PM". It does not count, and says no more than that
    /// once the race has started.
    public var alsoWhen: Text {
        // The week is the venue's. East of it, a race on its Sunday can be on the Monday after, a week from now.
        let isNear = race.start.day(in: timeZone).days(since: Day(now, in: timeZone)) < 7
        let day = dayText(isNear ? style.weekday(.wide) : style.weekday(.wide).month(.wide).day())
        guard let start = race.start.start else { return Text("Also on \(day)") }
        let time = Text(start, format: style.hour().minute())
        if start <= now { return Text("Also under way, since \(time)") }
        return race.start.day(in: timeZone) == Day(now, in: timeZone)
            ? Text("Also today, \(time)") : Text("Also on \(day), \(time)")
    }

    /// The same without what the countdown says already: the date in the last week, and before that the
    /// weekday.
    var shortWhen: Text {
        guard progress == nil, case .days(let day) = countdown else { return when }
        let isSoon = day.days(since: Day(now, in: timeZone)) <= 6
        let date = isSoon ? style.weekday(.abbreviated) : style.month(.abbreviated).day()
        if let start = race.start.start { return Text(start, format: date.hour().minute()) }
        return race.hasKnownStart ? when : venueDay(date)
    }

    /// The same beside the name, the longest first: the day and time in the last week, and before that the date. None
    /// when the headline says it.
    var briefWhens: [Text] {
        guard progress == nil, let countdown else { return [] }
        if case .days(let day) = countdown, day.days(since: Day(now, in: timeZone)) > 6 {
            return [dayText(style.month(.abbreviated).day())]
        }
        let weekday = style.weekday(.abbreviated)
        return [race.start.start.map { Text($0, format: weekday.hour().minute()) }, dayText(weekday)]
            .compactMap(\.self)
    }

    /// The day of a race without a start time. It is the venue's: elsewhere it can begin or end on the day beside it.
    private func venueDay(_ style: Date.FormatStyle) -> Text {
        race.atTheTrack(dayText(style), for: timeZone)
    }

    /// The first day, for the viewer if the time is known.
    private func dayText(_ style: Date.FormatStyle) -> Text {
        Text(race.start.day(in: timeZone).noon(in: timeZone), format: style)
    }

    private var style: Date.FormatStyle { Date.FormatStyle(timeZone: timeZone) }
}

extension BigRace {
    /// The short name, or a code such as "SIL" and "SAO" where that is too long for the round and corner shapes and for
    /// one line beside a countdown.
    var briefName: String {
        shortName.count <= 8
            ? shortName : shortName.folding(options: .diacriticInsensitive, locale: nil).prefix(3).uppercased()
    }

    /// Such as "Saturday, June 12", or "Feb 24 to Feb 27", for the viewer if the time is known.
    public func dateText(in timeZone: TimeZone) -> Text {
        let style = Date.FormatStyle(timeZone: timeZone)
        let first = start.day(in: timeZone).noon(in: timeZone)
        guard case .until(let last) = length else {
            let day = Text(first, format: style.weekday(.wide).month(.wide).day())
            return hasKnownStart ? day : atTheTrack(day, for: timeZone)
        }
        let short = style.month(.abbreviated).day()
        let days = Text("\(Text(first, format: short)) to \(Text(last.noon(in: timeZone), format: short))")
        return atTheTrack(days, for: timeZone)
    }

    /// What a `PosterDate` does not say: the weekday and the time, such as "Sat 1:40 PM" or "Sun, TBC".
    /// Something that goes on for days keeps both of its dates, because the last one is nowhere else.
    public func whenBesideDate(in timeZone: TimeZone) -> Text {
        if case .until = length {
            let dates = dateText(in: timeZone)
            return isCancelled ? Text("\(dates) · Cancelled") : dates
        }
        if isCancelled { return Text("Cancelled") }
        let weekday = Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated)
        if let start = start.start { return Text(start, format: weekday.hour().minute()) }
        return Text("\(atTheTrack(Text(day.noon(in: timeZone), format: weekday), for: timeZone)), TBC")
    }

    /// The days it is run on, short, such as "Jun 12 – 13": as many as at the venue, from the viewer's first one.
    public func shortDateText(in timeZone: TimeZone, locale: Locale = .current) -> String {
        let first = start.day(in: timeZone)
        let last = first.adding(days: Day(span.end - 1, in: self.timeZone).days(since: day))
        let style = Date.IntervalFormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day()
        return style.format(first.noon(in: timeZone)..<last.noon(in: timeZone))
    }

    /// Says so if the viewer's clocks differ from those at the track, where even the day can be another one.
    func atTheTrack(_ day: Text, for timeZone: TimeZone) -> Text {
        let noon = self.day.noon(in: self.timeZone)
        return self.timeZone.secondsFromGMT(for: noon) == timeZone.secondsFromGMT(for: noon)
            ? day : Text("\(day) at the track")
    }

    /// The start where the viewer is. Nil if the time is not known.
    public func startTimeText(in timeZone: TimeZone) -> Text? {
        start.start.map { Text($0, format: Date.FormatStyle(timeZone: timeZone).hour().minute()) }
    }

    /// The start on the clocks at the track, if they show another time: see `Session.trackTimeText`.
    public func trackTimeText(in timeZone: TimeZone, locale: Locale = .current) -> LocalizedStringResource? {
        Session(kind: .race, time: start).trackTimeText(at: self.timeZone, in: timeZone, locale: locale)
    }

    /// Nil for something that goes on for days, whose date says it.
    public var lengthText: LocalizedStringResource? {
        switch length {
        case .hours(let hours): "\(hours) hours"
        case .about(let hours): "About \(hours) hours"
        case .until: nil
        }
    }

    /// Whether it is a race whose start time the organiser has not published.
    public var isMissingTime: Bool { !hasKnownStart && !isCancelled }
}

extension SessionOutlook {
    /// The Grand Prix in a small line below a big race, such as "Bahrain GP in 78 days", and the same without its name.
    /// None if no Grand Prix is known.
    ///
    /// It is plain text, right until midnight: `UpNext` changes then.
    var secondLines: [LocalizedStringResource] {
        guard let race = session?.race else { return [] }
        // The race itself, as people count, and not the first practice. It is always days away while a big race leads.
        // Nobody can count down to one that is not confirmed.
        guard race.status == .scheduled, let day = race.raceTime?.day(in: timeZone) else {
            return ["Then \(race.shortName)"]
        }
        let days = Countdown.days(to: day).shortText(at: now, in: timeZone)
        return ["\(race.shortName) in \(days)", "Grand Prix in \(days)"]
    }
}

/// The Grand Prix below a big race: with its name where there is room for it.
struct GrandPrixLine: View {
    let outlook: SessionOutlook

    var body: some View {
        let lines = outlook.secondLines
        if let line = lines.first {
            ViewThatFits(in: .horizontal) {
                ForEach(lines.indices, id: \.self) { Text(lines[$0]) }
            }
            .accessibilityElement()
            .accessibilityLabel(Text(line))
        }
    }
}
