import Foundation

/// What someone chose about notifications and alarms.
public struct ReminderSettings: Equatable, Sendable {
    /// The choices for how long before a session, in minutes and longest first. Zero is at the start.
    public static let leads = [60, 30, 15, 10, 5, 0]

    public var followed: Set<SessionGroup> = [.race, .sprint, .qualifying]
    public var notifies = false
    /// How long before the start a notification comes, in minutes.
    public var lead = 15
    public var wakingHours = WakingHours()

    /// Whether the app asks about an alarm for a session at night.
    public var offersAlarms = true
    /// Whether a notification asks too, on the evening before.
    public var offersInEvening = false
    /// How long before the start an alarm rings, in minutes.
    public var alarmLead = 15
    /// The answers so far. One for the session itself counts more than a rule.
    var answers: [AlarmAnswer] = []
    public internal(set) var rules: Set<AlarmRule> = []
    /// The big races to notify about. It does not depend on `notifies`, which is for the Grands Prix.
    var notifiedBigRaces: Set<SessionReference> = []
    /// Whether the first screen asks about a reminder for a great race.
    public var suggestsBigRaceReminders = true
    /// Whether the question can come as a notification too.
    public var notifiesOfBigRaceSuggestions = false

    public init() {
        // The defaults are above.
    }
}

extension ReminderSettings: Codable {
    enum CodingKeys: CodingKey {
        case followed, notifies, lead, wakingHours, offersAlarms, offersInEvening, alarmLead, answers, rules,
            notifiedBigRaces, suggestsBigRaceReminders, notifiesOfBigRaceSuggestions
    }

    /// Takes the default for whatever an older version of the app did not save.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        followed = try values.decodeIfPresent(Set<SessionGroup>.self, forKey: .followed) ?? followed
        notifies = try values.decodeIfPresent(Bool.self, forKey: .notifies) ?? notifies
        lead = try values.decodeIfPresent(Int.self, forKey: .lead) ?? lead
        wakingHours = try values.decodeIfPresent(WakingHours.self, forKey: .wakingHours) ?? wakingHours
        offersAlarms = try values.decodeIfPresent(Bool.self, forKey: .offersAlarms) ?? offersAlarms
        offersInEvening = try values.decodeIfPresent(Bool.self, forKey: .offersInEvening) ?? offersInEvening
        alarmLead = try values.decodeIfPresent(Int.self, forKey: .alarmLead) ?? alarmLead
        answers = try values.decodeIfPresent([AlarmAnswer].self, forKey: .answers) ?? answers
        rules = try values.decodeIfPresent(Set<AlarmRule>.self, forKey: .rules) ?? rules
        notifiedBigRaces =
            try values.decodeIfPresent(Set<SessionReference>.self, forKey: .notifiedBigRaces) ?? notifiedBigRaces
        suggestsBigRaceReminders =
            try values.decodeIfPresent(Bool.self, forKey: .suggestsBigRaceReminders) ?? suggestsBigRaceReminders
        notifiesOfBigRaceSuggestions =
            try values.decodeIfPresent(Bool.self, forKey: .notifiesOfBigRaceSuggestions) ?? notifiesOfBigRaceSuggestions
    }
}
