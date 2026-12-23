import Foundation

/// What someone chose about notifications.
public struct ReminderSettings: Equatable, Sendable {
    /// The choices for how long before a session, in minutes and longest first. Zero is at the start.
    public static let leads = [60, 30, 15, 10, 5, 0]

    public var followed: Set<SessionGroup> = [.race, .sprint, .qualifying]
    public var notifies = false
    /// How long before the start a notification comes, in minutes.
    public var lead = 15
    public var wakingHours = WakingHours()

    public init() {
        // The defaults are above.
    }
}

extension ReminderSettings: Codable {
    enum CodingKeys: CodingKey {
        case followed, notifies, lead, wakingHours
    }

    /// Takes the default for whatever an older version of the app did not save.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        followed = try values.decodeIfPresent(Set<SessionGroup>.self, forKey: .followed) ?? followed
        notifies = try values.decodeIfPresent(Bool.self, forKey: .notifies) ?? notifies
        lead = try values.decodeIfPresent(Int.self, forKey: .lead) ?? lead
        wakingHours = try values.decodeIfPresent(WakingHours.self, forKey: .wakingHours) ?? wakingHours
    }
}
