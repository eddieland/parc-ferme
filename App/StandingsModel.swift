import OSLog
import ParcFermeKit
import WidgetKit

/// The standings that may show, for every screen of the app, so that none keeps a table that is covered by now.
@Observable @MainActor
final class StandingsModel {
    private(set) var outlooks = read()
    private(set) var showsResults = SeasonStore.shared.showsResults
    /// For a moment after a cover was lifted. The next one, for a later race, takes its place on the screen, and a
    /// second tap must not lift that too.
    private(set) var isResting = false

    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "standings")

    func update() {
        outlooks = Self.read()
        showsResults = SeasonStore.shared.showsResults
    }

    func lift(_ cover: StandingsOutlook.Cover) {
        guard !isResting else { return }
        isResting = true
        change { try SeasonStore.shared.lift(cover) }
        Task {
            try? await Task.sleep(for: .seconds(1))
            isResting = false
        }
    }

    /// Lifts what was lifted on the watch.
    func lift(_ results: LiftedResults) { change { try SeasonStore.shared.lift(results, at: .now) } }

    func setShowsResults(_ shows: Bool) { change { try SeasonStore.shared.setShowsResults(shows) } }

    /// Does nothing more if that changes nothing.
    private func change(_ work: () throws -> Bool) {
        do {
            guard try work() else { return }
        } catch {
            log.error("What may show was not saved: \(error)")
        }
        update()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await WatchLink.shared.send() }
    }

    private static func read() -> [Championship: StandingsOutlook] {
        Dictionary(
            uniqueKeysWithValues: Championship.allCases.map { ($0, SeasonStore.shared.standings($0, at: .now)) })
    }
}
