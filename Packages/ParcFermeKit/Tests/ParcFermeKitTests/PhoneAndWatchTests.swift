import Foundation
import Testing

@testable import ParcFermeKit

private let official = "2030-03-10T15:00:00Z"
private let own = "2030-03-10T16:30:00Z"

/// An iPhone and its watch, each with its own calendar. The watch hears of the person's own starts from the iPhone.
struct PhoneAndWatchTests {
    private let phone = Device("2030-03-08T12:00:00Z", published: [])
    private let watch = Device("2030-03-08T12:00:00Z", published: [])
    private let defaults: UserDefaults
    private let suite = "PhoneAndWatchTests-\(UUID().uuidString)"

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    private func advance(to now: String) { (phone.now, watch.now) = (date(now), date(now)) }

    private func fetch(_ device: Device, _ start: String) async -> Bool {
        device.serve(2030, [.sample(times: [.race: start])])
        return await device.updater.refresh()
    }

    private func setStart(_ start: String?) throws {
        let season = try #require(phone.store.season(at: phone.now))
        try phone.store.choices.change { choices in
            choices.setStart(start.map(date), of: .race, in: season.races[0], of: season, at: phone.now)
        }
    }

    /// As the two apps do it, through the message.
    private func send() throws {
        let sent = PhoneChoices(
            theme: .lime, favourites: [:], sessions: try? phone.store.choices.choices(),
            calendarChange: phone.store.lastCalendarChange(at: phone.now))
        let received = try #require(PhoneChoices(message: sent.message))
        #expect(received == sent)
        PhoneChoicesStore(defaults: defaults, seasons: watch.store).choices = received
        defaults.removePersistentDomain(forName: suite)
    }

    private var onTheWatch: Session? { watch.store.season(at: watch.now)?.races.first?.sessions.first }

    @Test func anOwnStartComesAndGoes() async throws {
        #expect(await fetch(phone, official))
        #expect(await fetch(watch, official))
        try setStart(own)
        try send()
        #expect(onTheWatch?.time == .at(date(own)) && onTheWatch?.own?.official == date(official))
        try setStart(nil)
        try send()
        #expect(onTheWatch?.time == .at(date(official)) && onTheWatch?.own == nil)
        // Neither is a reason to ask the API again.
        #expect(await fetch(watch, official) == false)
    }

    /// The watch has not heard of the new official start yet, so it asks, and does not go back to the old one for long.
    @Test func theWatchAsksAgainWhenTheIPhoneHasFoundAChange() async throws {
        #expect(await fetch(phone, official))
        advance(to: "2030-03-09T17:30:00Z")
        #expect(await fetch(watch, official))
        try setStart(own)
        try send()
        advance(to: "2030-03-09T18:00:00Z")
        #expect(await fetch(watch, official) == false)
        #expect(await fetch(phone, "2030-03-10T14:00:00Z"))
        try send()
        #expect(await fetch(watch, "2030-03-10T14:00:00Z"))
        #expect(onTheWatch?.time == .at(date("2030-03-10T14:00:00Z")) && onTheWatch?.own == nil)
        // Once is enough.
        watch.now += 60
        try send()
        #expect(await fetch(watch, "2030-03-10T14:00:00Z") == false)
    }

    @Test func aWatchThatKnowsItAlreadyDoesNotAsk() async throws {
        #expect(await fetch(phone, official))
        #expect(await fetch(watch, official))
        advance(to: "2030-03-09T18:00:00Z")
        #expect(await fetch(phone, "2030-03-10T14:00:00Z"))
        watch.now += 60
        #expect(await fetch(watch, "2030-03-10T14:00:00Z"))
        try send()
        watch.now += 60
        #expect(await fetch(watch, "2030-03-10T14:00:00Z") == false)
    }

    /// The server's own wait comes first, and so does the one after a failure. A date in the future counts for nothing.
    @Test func theLimitsStillHold() async {
        #expect(await fetch(watch, official))
        watch.store.phoneChange = watch.now + 3600
        watch.now += 60
        #expect(await fetch(watch, official) == false)

        watch.store.phoneChange = watch.now
        watch.server.reply { _ in (429, ["Retry-After": "7200"], Data()) }
        #expect(await watch.updater.refresh() == false)
        let count = watch.server.requests.count
        watch.now += 3600
        watch.store.phoneChange = watch.now
        await watch.updater.refresh()
        #expect(watch.server.requests.count == count)
    }

    /// An older app does not say anything about sessions, and an iPhone that is locked after a restart cannot.
    @Test func withoutWordTheWatchKeepsWhatItHas() async throws {
        #expect(await fetch(phone, official))
        #expect(await fetch(watch, official))
        try setStart(own)
        try send()
        for sessions in [nil, "damaged"] as [Any?] {
            var message = PhoneChoices(theme: .lime, favourites: [:]).message
            message["sessions"] = sessions
            PhoneChoicesStore(defaults: defaults, seasons: watch.store).choices = try #require(
                PhoneChoices(message: message))
            #expect(onTheWatch?.own != nil)
        }
        defaults.removePersistentDomain(forName: suite)
    }
}
