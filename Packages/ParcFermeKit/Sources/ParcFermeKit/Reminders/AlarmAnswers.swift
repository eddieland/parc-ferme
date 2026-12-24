import Foundation

/// A yes or a no to the alarm for one session.
public struct AlarmAnswer: Hashable, Codable, Sendable {
    let session: SessionReference
    let isYes: Bool
    /// How long before the start it rings, in minutes, if that is not the usual choice.
    let lead: Int?
}

/// A yes for every session of one kind at night, in one season.
public struct AlarmRule: Hashable, Codable, Sendable, Identifiable {
    public let year: Int
    public let group: SessionGroup

    public var id: String { "\(year), \(group.rawValue)" }
}

extension ReminderSettings {
    /// Says yes or no to one session. It counts more than a yes for all of its kind.
    public mutating func answer(_ isYes: Bool, for session: SessionReference, lead: Int? = nil) {
        answers.removeAll { $0.session == session }
        answers.append(AlarmAnswer(session: session, isYes: isYes, lead: lead))
    }

    /// Says yes to this session and to every later one of its kind at night this season.
    public mutating func acceptAll(like session: SessionReference) {
        answers.removeAll { $0.session == session }
        rules.insert(AlarmRule(year: session.year, group: session.kind.group))
    }

    /// How long before this session its alarm rings, in minutes, if it has a choice of its own under this name.
    public func ownLead(for session: SessionReference) -> Int? { answers.last { $0.session == session }?.lead }

    /// Ends a rule. The alarms that were set by it go too, unless a session has a yes of its own.
    public mutating func remove(_ rule: AlarmRule) { rules.remove(rule) }
}
