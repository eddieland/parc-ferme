import Foundation
import Testing

@testable import ParcFermeKit

/// One phone, from one moment to the next.
final class Phone {
    let store: ReminderStore
    let system: FakeSystem
    var timeZone = zone("Europe/London")
    private(set) var plan: ReminderPlan?
    private(set) var heard: [PlannedNotification] = []
    private var record: SeasonRecord?
    /// What the person has chosen, as in the app's file.
    var choices = SessionChoices()

    /// The calendar with the person's own starts.
    var season: Season? { record?.season(published: []).with(choices) }

    init(_ store: ReminderStore, _ system: FakeSystem, _ settings: ReminderSettings) throws {
        (self.store, self.system) = (store, system)
        try store.save(settings)
    }

    /// The titles of the notifications about changes since the last time.
    func news() -> [String] {
        defer { heard = [] }
        return heard.filter { [.news, .change].contains($0.kind) }.map(\.title)
    }

    var cards: [String] { (plan?.news.map(\.title) ?? []) + (plan?.changes.map(\.title) ?? []) }

    func fetch(_ now: String, _ races: [Race], cancelled: [Race] = [], isOpen: Bool = false) async throws {
        let before = record?.season(published: [])
        var new = SeasonRecord.updated(record, year: 2030, races: races, at: date(now))
        new.cancelled = cancelled.map { CancelledRace(name: $0.name, circuitName: $0.circuitName) }
        new.noteMoves(since: before, record, published: [])
        record = new
        try await run(now, isOpen: isOpen)
    }

    func run(_ now: String, isOpen: Bool = false, readsAll: Bool = false) async throws {
        heard += await system.pass(until: date(now))
        let season = try #require(season)
        plan = try await ReminderSync(store: store, system: system).run(
            now: date(now), timeZone: timeZone, isOpen: isOpen, dismissed: readsAll ? plan?.changes ?? [] : [],
            read: readsAll ? plan?.news ?? [] : []
        ) { season }
    }
}
