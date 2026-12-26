import Foundation

/// Where the first screen asks about a race, given what it already shows above the news.
public enum BigRaceSuggestionPlacement: Equatable, Sendable {
    case poster, row, afterNews

    /// The leading race belongs to the poster. The shared row appears only when there is no leading big race.
    public init(race: BigRace.ID, poster: BigRace.ID?, row: BigRace.ID?) {
        if let poster {
            self = poster == race ? .poster : .afterNews
        } else {
            self = row == race ? .row : .afterNews
        }
    }
}

extension ReminderPlan {
    /// The next great race to ask about on the first screen, and when the answer might change.
    public static func bigRaceSuggestion(
        season: Season, bigRaces: [BigRace], settings: ReminderSettings, now: Date, timeZone: TimeZone
    ) -> (race: BigRace?, nextChange: Date?) {
        guard settings.suggestsBigRaceReminders else { return (nil, nil) }
        let offers = BigRaceSuggestions(
            season: season, races: bigRaces, settings: settings, now: now, timeZone: timeZone)
        return (offers.race(at: now), offers.nextChange(after: now))
    }
}

/// The weeks when the app can ask and the hours that belong to a Grand Prix.
private struct BigRaceSuggestions {
    struct Offer {
        let race: BigRace
        let week: Range<Date>
    }

    private static let day: TimeInterval = 24 * 3600

    let offers: [Offer]
    private let grandsPrix: [Range<Date>]

    init(season: Season, races: [BigRace], settings: ReminderSettings, now: Date, timeZone: TimeZone) {
        offers = races.compactMap { race -> Offer? in
            guard !race.isForFollowersOnly, !race.isCancelled, let start = race.start.start, start > now,
                settings.reminderChoice(for: race) == nil,
                !RaceKeyTime.allCases.contains(where: { settings.reminderChoice(for: race, keyTime: $0) != nil })
            else { return nil }
            // The list can also have several days of testing.
            if case .until = race.length { return nil }
            return Offer(race: race, week: (start - ReminderPlan.offerTime)..<start)
        }
        .sorted { ($0.week.upperBound, $0.race.id) < ($1.week.upperBound, $1.race.id) }
        grandsPrix = season.races.filter { $0.status != .cancelled }.flatMap { race in
            race.sessions.map { session in
                if let start = session.time.start {
                    let end = race.sessionUnderWay(at: start)?.until ?? start + session.kind.usualLength
                    return (start - Self.day)..<end
                }
                let zone = race.timeZone ?? timeZone
                let day = session.time.day(in: zone)
                return (day.start(in: zone) - Self.day)..<day.end(in: zone)
            }
        }
        .filter { $0.upperBound > now }
    }

    func race(at now: Date) -> BigRace? {
        guard !grandsPrix.contains(where: { $0.contains(now) }) else { return nil }
        return offers.first { $0.week.contains(now) }?.race
    }

    func nextChange(after now: Date) -> Date? {
        guard !offers.isEmpty else { return nil }
        return (offers.map(\.week) + grandsPrix)
            .flatMap { [$0.lowerBound, $0.upperBound] }
            .filter { $0 > now }
            .min()
    }

    /// The first moment that belongs to the offer, in waking hours and outside a Grand Prix.
    func fireDate(
        for offer: Offer, after earliest: Date, hours: WakingHours, timeZone: TimeZone
    ) -> Date? {
        var from = max(offer.week.lowerBound, earliest)
        while let date = hours.firstAwake(from: from, in: timeZone), offer.week.contains(date) {
            if let grandPrix = grandsPrix.first(where: { $0.contains(date) }) {
                from = grandPrix.upperBound
            } else if hours.contains(date, in: timeZone) {
                return date
            } else {
                // The clocks can skip the entire waking period.
                from = date + 1
            }
        }
        return nil
    }
}

extension ReminderPlanner {
    /// Questions fill only the places left after the rest of the plan.
    mutating func addBigRaceSuggestions() {
        let room = ReminderPlan.limit - plan.notifications.count
        guard settings.notifiesOfBigRaceSuggestions, access.canNotify, room > 0 else { return }
        let offers = BigRaceSuggestions(
            season: season, races: bigRaces, settings: settings, now: now, timeZone: timeZone)
        let suggestions = offers.offers.compactMap { bigRaceSuggestion(for: $0, among: offers) }
        guard !suggestions.isEmpty else { return }
        plan.notifications.append(contentsOf: suggestions.prefix(room))
        plan.notifications.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
    }

    private func bigRaceSuggestion(
        for offer: BigRaceSuggestions.Offer, among offers: BigRaceSuggestions
    ) -> PlannedNotification? {
        let reference = offer.race.reference
        guard !record.suggestedBigRaces.contains(reference) else { return nil }
        let id = "\(PlannedNotification.idPrefix)big race suggestion, \(reference.id)"
        let start = offer.week.upperBound
        let pending = record.notifications.first { $0.id == id && $0.marks.first?.start == start }?.fireDate
        // A question newly planned during the week gives iOS a minute to take it. A pending one can come sooner.
        let soon = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate + 60).rounded(.up))
        let earliest = min(pending ?? soon, soon)
        guard let date = offers.fireDate(for: offer, after: earliest, hours: hours, timeZone: timeZone) else {
            return nil
        }
        let style = Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).month().day().hour().minute()
        let when = start.formatted(style)
        let body = String(localized: "\(when). Would you like a reminder?")
        // Give iOS the numbers on the device's calendar without tying them to a time zone.
        var calendar = locale.calendar
        calendar.timeZone = timeZone
        let localTime = calendar.dateComponents([.era, .year, .month, .day, .hour, .minute, .second], from: date)
        return PlannedNotification(
            id: id, kind: .bigRaceSuggestion, fireDate: date, title: offer.race.name, body: body,
            marks: [SessionMark(session: reference, start: start)], localTime: localTime)
    }
}
