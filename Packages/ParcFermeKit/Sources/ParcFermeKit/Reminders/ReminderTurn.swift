import Foundation

/// The right to change what iOS holds, for one run.
///
/// The app and its widgets share one record, and two runs at once could set something twice or not at all. A run takes
/// time, in which iOS can suspend its process for hours, so a turn ends by itself. Whoever has lost it must stop.
struct ReminderTurn: Codable, Equatable {
    /// Longer than any step of a run.
    static let length: TimeInterval = 10

    struct Lost: Error {}
    /// Somebody else had the turn for all the time that there was to wait.
    struct Unavailable: Error {}

    let id: UUID
    let until: Date

    /// An end that is too far away comes from a clock that was wrong.
    func isOver(at now: Date) -> Bool { until <= now || until > now + 2 * Self.length }
}

extension ReminderStore {
    /// Takes the turn if nobody else has it.
    func takeTurn(_ id: UUID, at now: Date) throws -> Bool {
        try whileLocked(turnLock) {
            if let turn, turn.id != id, !turn.isOver(at: now) { return false }
            try write(ReminderTurn(id: id, until: now + ReminderTurn.length), "turn")
            return true
        }
    }

    /// Gives the one whose turn it is more time, and saves its record. Throws if somebody else has taken the turn.
    func keepTurn(_ id: UUID, at now: Date, saving record: ReminderRecord? = nil) throws {
        try whileLocked(turnLock) {
            guard let turn, turn.id == id else { throw ReminderTurn.Lost() }
            // Nobody has taken it, so it does not matter if its time is over.
            if turn.until < now + ReminderTurn.length / 2 || turn.isOver(at: now) {
                try write(ReminderTurn(id: id, until: now + ReminderTurn.length), "turn")
            }
            if let record { try save(record) }
        }
    }

    func endTurn(_ id: UUID) {
        try? whileLocked(turnLock) {
            if turn?.id == id { try remove("turn") }
        }
    }

    /// A damaged one counts as none.
    private var turn: ReminderTurn? { try? read("turn") }
    private var turnLock: URL { url("turn").appendingPathExtension("lock") }
}
