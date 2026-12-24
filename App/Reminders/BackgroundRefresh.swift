import BackgroundTasks
import ParcFermeKit
import UIKit
import WidgetKit

/// Reads the calendar and plans again while the app is closed. iOS decides when, and whether at all.
enum BackgroundRefresh {
    /// As in the Info.plist.
    static let id: String = {
        let ids = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        guard let id = ids?.first else { fatalError("The Info.plist does not name the background refresh") }
        return id
    }()

    /// The calendar changes rarely, and `SeasonUpdater` asks the API once or twice a day at most.
    private static let wait: TimeInterval = 12 * 3600

    /// Asks for the next one. It takes the place of an earlier request.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = .now.addingTimeInterval(wait)
        // It fails in the simulator, and where Background App Refresh is off: the settings screen says that.
        try? BGTaskScheduler.shared.submit(request)
    }

    static func run(_ reminders: ReminderModel) async {
        schedule()
        // First with what is on the device: there is little time, and the network can use it all up.
        await reminders.sync()
        if await fetch(.calendar) {
            await reminders.sync()
            WidgetCenter.shared.reloadAllTimelines()
        }
        if await fetch(.standings) { WidgetCenter.shared.reloadAllTimelines() }
        await WatchLink.shared.send()
    }

    /// Asks the API, but does not wait longer than iOS allows: then this task is cancelled. The request goes on if it
    /// can, and the next sync uses its answer.
    private static func fetch(_ subject: SeasonStore.Subject) async -> Bool {
        let (results, result) = AsyncStream.makeStream(of: Bool.self)
        Task {
            result.yield(await SeasonUpdater.live?.refresh(subject) ?? false)
            result.finish()
        }
        return await results.first { _ in true } ?? false
    }
}
