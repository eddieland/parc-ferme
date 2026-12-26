import CryptoKit
import Foundation

/// A session that starts while someone sleeps, with the moment an alarm rings for it.
public struct NightSession: Hashable, Codable, Sendable, Identifiable {
    public enum Answer: String, Codable, Sendable {
        case open, yes, declined
    }

    public let session: SessionReference
    public let raceName: String
    public let kind: SessionKind
    public let isConfirmed: Bool
    /// Whether the person has set this start themselves.
    public let isOwn: Bool
    public let start: Date
    public let ringsAt: Date
    public let answer: Answer

    public var id: String { session.id }
    /// "Race, Australian Grand Prix"
    public var name: String { "\(String(localized: kind.name)), \(raceName)" }
}

/// An alarm that should be set, or is.
public struct SessionAlarm: Hashable, Codable, Sendable, Identifiable {
    public let session: SessionReference
    public let raceName: String
    public let kind: SessionKind
    public let isConfirmed: Bool
    /// Whether the person has set this start themselves.
    public var isOwn = false
    public let start: Date
    public let fireDate: Date

    /// What the alarm says. The beginning is all that fits in the Dynamic Island, so the most important comes first.
    public var title: String {
        "\(session.title(start: start, at: fireDate)): \(raceName)"
            + "\(isConfirmed ? "" : " (not confirmed)")\(isOwn ? " (your own time)" : "")"
    }

    public var name: String { "\(String(localized: session.keyTime?.title ?? kind.name)), \(raceName)" }

    var mark: SessionMark { SessionMark(session: session, start: start) }

    /// Made from everything the alarm is, because iOS cannot change an alarm. A changed one is another alarm, and an
    /// unchanged one has the same ID in every run, so that it is never set twice.
    public var id: UUID {
        let text = "\(session.id)|\(start.timeIntervalSince1970)|\(fireDate.timeIntervalSince1970)|\(title)"
        var bytes = Array(SHA256.hash(data: Data(text.utf8)).prefix(16))
        // The marks of a UUID that is made from a hash.
        bytes[6] = bytes[6] & 0x0F | 0x80
        bytes[8] = bytes[8] & 0x3F | 0x80
        let digits = bytes.map { byte in (byte < 16 ? "0" : "") + String(byte, radix: 16) }.joined()
        var parts: [Substring] = []
        var rest = digits[...]
        for length in [8, 4, 4, 4, 12] {
            parts.append(rest.prefix(length))
            rest = rest.dropFirst(length)
        }
        guard let id = UUID(uuidString: parts.joined(separator: "-")) else { preconditionFailure("Not a UUID") }
        return id
    }
}

extension SessionAlarm {
    /// Older versions of the app knew no starts of the person's own.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        session = try values.decode(SessionReference.self, forKey: .session)
        raceName = try values.decode(String.self, forKey: .raceName)
        kind = try values.decode(SessionKind.self, forKey: .kind)
        isConfirmed = try values.decode(Bool.self, forKey: .isConfirmed)
        isOwn = try values.decodeIfPresent(Bool.self, forKey: .isOwn) ?? false
        start = try values.decode(Date.self, forKey: .start)
        fireDate = try values.decode(Date.self, forKey: .fireDate)
    }
}

/// Something the app did to an alarm by itself, which the person has to know.
public struct AlarmChange: Hashable, Codable, Sendable, Identifiable {
    enum Event: String, Codable {
        case moved, notConfirmed, setAgain, removed
    }

    /// Why an alarm was removed.
    enum Reason: String, Codable {
        case gone, cancelled, dropped, timeUnknown, refused, byDay
    }

    var session: SessionReference
    let event: Event
    /// Of a removal, unless it was only too late for the alarm.
    let reason: Reason?
    /// The start that the person knew before, or nil if they knew none.
    var oldStart: Date?
    /// "Race, Australian Grand Prix"
    public internal(set) var name: String
    /// As of the last plan: it names times, which depend on the choices and on where the person is.
    public internal(set) var text: String
    /// When a notification says it. Nil once one has, or once the app has shown it.
    var notifiesAt: Date?
    /// What the person knows about starts after reading it.
    var tells: Set<ToldStart> = []
    /// It is of no use any more from then on.
    let expires: Date

    /// One for each session: only the latest change counts.
    public var id: String { session.id }
    var notificationID: String { "\(PlannedNotification.idPrefix)change, \(id)" }
    /// Whether it also says that the start is another one, or that there is none.
    var tellsStart: Bool { event != .notConfirmed && reason != .refused }

    /// Whether this is the change that the person has read, and not a later one of the same alarm.
    func isSame(as other: Self) -> Bool {
        id == other.id && event == other.event && reason == other.reason
            && Set(tells.map(\.state)) == Set(other.tells.map(\.state))
    }

    public var title: String {
        switch event {
        case .moved: "Alarm moved"
        case .notConfirmed: "Not confirmed"
        case .setAgain: "Alarm set again"
        case .removed: "Alarm removed"
        }
    }
}

extension AlarmChange {
    /// Older versions of the app did not save what a change tells.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        session = try values.decode(SessionReference.self, forKey: .session)
        event = try values.decode(Event.self, forKey: .event)
        reason = try values.decodeIfPresent(Reason.self, forKey: .reason)
        oldStart = try values.decodeIfPresent(Date.self, forKey: .oldStart)
        name = try values.decode(String.self, forKey: .name)
        text = try values.decode(String.self, forKey: .text)
        notifiesAt = try values.decodeIfPresent(Date.self, forKey: .notifiesAt)
        tells = try values.decodeIfPresent(Set<ToldStart>.self, forKey: .tells) ?? []
        expires = try values.decode(Date.self, forKey: .expires)
    }
}
