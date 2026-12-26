import OSLog
import ParcFermeKit
import SwiftUI

/// The reminder settings for the app's views. Saves each change and brings what iOS holds in line with it.
@Observable @MainActor
final class ReminderModel {
    private(set) var settings = ReminderSettings()
    /// Nil until the first sync, and until the next one after notifications are turned on or off.
    private(set) var plan: ReminderPlan?
    /// Whether the last sync failed, so that waiting for a plan does not help.
    private(set) var isUnplanned = false
    /// Nil until the first sync.
    private(set) var permission: ReminderPermission?
    private(set) var alarmPermission = ReminderPermission.notAsked
    /// Where the person is, as of the last sync. Views that show a time read it here, so that they follow a change.
    private(set) var timeZone = TimeZone.current
    /// The saved settings are damaged. Until the person has read that, what is pending stays as it is.
    private(set) var areDamaged = false
    /// Set by a tap on the question, also when it is what starts the app.
    var suggestedRaceToOpen: BigRace.ID?

    private let store: ReminderStore
    private let system = SystemReminders()
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "reminders")
    private var isLoaded = false
    private var running: Task<Void, Never>?
    private var isOutdated = false
    /// Whether the list with the news and the changes is on the screen. Behind another screen nobody reads it.
    private var showsList = true
    private var dismissed: [AlarmChange] = []
    private var read: [StartNews] = []
    /// The starts that a yes was given for since the last plan.
    private var accepted: [SeenStart] = []

    init(store: ReminderStore = .shared) {
        self.store = store
        load()
    }

    /// Whether this process may touch what iOS holds: not when it only hosts the tests.
    private static let isLive = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil

    func change(_ edit: (inout ReminderSettings) -> Void) {
        save(edit)
        Task { await sync() }
    }

    private func save(_ edit: (inout ReminderSettings) -> Void) {
        load()
        // A button on a notification can come here first. Nothing may replace the settings before the person knows.
        guard !areDamaged else { return }
        let old = settings
        edit(&settings)
        do {
            try store.save(settings)
            isLoaded = true
        } catch {
            // The screen then shows what counts.
            settings = old
            log.error("The settings were not saved: \(error)")
        }
    }

    /// Goes back to the defaults, because nothing can bring damaged settings back.
    func reset() {
        do {
            try store.save(ReminderSettings())
            areDamaged = false
        } catch {
            log.error("The settings were not reset: \(error)")
        }
        Task { await sync() }
    }

    /// Turns notifications on or off. iOS asks for permission the first time they are turned on, and never before.
    func setNotifies(_ notifies: Bool) {
        change { $0.notifies = notifies }
        // The old plan is empty, which would read as if there were nothing to plan.
        plan = nil
        if notifies { askToNotify() }
    }

    /// Offers in the evening come as notifications, so they need the same permission.
    func setOffersInEvening(_ offers: Bool) {
        change { $0.offersInEvening = offers }
        if offers { askToNotify() }
    }

    func askToNotify() {
        guard Self.isLive else { return }
        Task {
            await system.notifications.askPermission()
            // Shown at once. The plan takes longer.
            permission = await system.notifications.permission()
            await sync()
        }
    }

    // MARK: Alarms

    /// Sets an alarm for each of these sessions. The first yes is also when iOS asks for permission.
    func setAlarms(for sessions: [SessionReference]) async {
        accepted += plan?.startsSeen(of: sessions) ?? []
        save { settings in
            for session in sessions { settings.answer(true, for: session) }
        }
        await askForAlarms()
    }

    /// Sets an alarm for this session and for all of its kind at night this season.
    func setAlarms(like session: SessionReference) async {
        accepted += plan?.startsSeen(of: [session]) ?? []
        save { $0.acceptAll(like: session) }
        await askForAlarms()
    }

    func removeAlarms(for sessions: [SessionReference]) async {
        save { settings in
            for session in sessions { settings.answer(false, for: session) }
        }
        await sync()
    }

    /// Notes whether the list is on the screen. What it shows from then on needs no notification.
    func setShowsList(_ shows: Bool) {
        guard shows != showsList else { return }
        showsList = shows
        if shows { Task { await sync() } }
    }

    /// Takes a change to an alarm off the screen.
    func dismiss(_ change: AlarmChange) {
        dismissed.append(change)
        Task { await sync() }
    }

    /// Takes news about a start off the screen.
    func dismiss(_ news: StartNews) {
        read.append(news)
        Task { await sync() }
    }

    func askForAlarms() async {
        if Self.isLive { await system.alarms.askPermission() }
        await sync()
    }

    // MARK: Big races

    /// The race's own screen can also ask iOS for permission. A suggestion only saves the choice.
    func setReminder(
        _ reminder: BigRaceReminder, for race: BigRace, keyTime: RaceKeyTime? = nil, asksPermission: Bool = true
    ) {
        change { $0.setReminder(reminder, for: race, keyTime: keyTime) }
        guard asksPermission else { return }
        switch reminder {
        case .off: break
        case .notification: askToNotify()
        case .alarm: Task { await askForAlarms() }
        }
    }

    // MARK: The plan

    /// Plans again. Any number can ask at once: they share one run, or wait for one more if something has changed.
    func sync() async {
        isOutdated = true
        if let running {
            await running.value
            return
        }
        // Whoever says yes to an alarm and leaves the app at once still gets it.
        let time = UIApplication.shared.beginBackgroundTask()
        let task = Task {
            defer { UIApplication.shared.endBackgroundTask(time) }
            while isOutdated {
                isOutdated = false
                await syncOnce()
            }
            running = nil
        }
        running = task
        await task.value
    }

    /// Whether the person sees the list with the news and the changes now.
    private var isReading: Bool { showsList && UIApplication.shared.applicationState == .active }

    private func syncOnce() async {
        guard Self.isLive else { return }
        load()
        let (dismissed, read, accepted) = (dismissed, read, accepted)
        timeZone = .current
        do {
            try SeasonStore.shared.forgetOldStarts(at: .now)
        } catch {
            log.error("The session choices were not tidied up: \(error)")
        }
        do {
            // Before the first unlock after a restart, the files cannot be read. What is pending stays.
            let new = try await ReminderSync(store: store, system: system).run(
                timeZone: timeZone, dismissed: dismissed, read: read, accepted: accepted
            ) {
                try ReminderMoment(
                    season: SeasonStore.shared.readableSeason(at: .now), bigRaces: BigRaceStore.shared.races,
                    now: .now, hiddenBigRaces: BigRaceStore.shared.hidden,
                    isOpen: await self.isReading)
            }
            guard let new else { return }
            plan = new
            isUnplanned = false
            self.dismissed.removeAll(where: dismissed.contains)
            self.read.removeAll(where: read.contains)
            self.accepted.removeAll(where: accepted.contains)
        } catch {
            isUnplanned = true
            log.error("The reminders were not planned: \(error)")
        }
        permission = await system.notifications.permission()
        alarmPermission = system.alarms.permission()
    }

    private func load() {
        guard !isLoaded else { return }
        do {
            settings = try store.settings()
            isLoaded = true
        } catch is DecodingError {
            areDamaged = true
        } catch {
            log.error("The settings were not read: \(error)")
        }
    }
}

extension View {
    /// Plans again when the clock or the time zone changes while the app is open, and asks for the background refresh.
    func keepsReminders(_ reminders: ReminderModel) -> some View { modifier(ReminderKeeper(reminders: reminders)) }
}

private struct ReminderKeeper: ViewModifier {
    let reminders: ReminderModel
    @Environment(\.scenePhase) private var scenePhase
    private let zoneChanges = NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
    private let clockChanges = NotificationCenter.default.publisher(
        for: UIApplication.significantTimeChangeNotification)

    func body(content: Content) -> some View {
        content
            .onReceive(zoneChanges) { _ in Task { await reminders.sync() } }
            .onReceive(clockChanges) { _ in Task { await reminders.sync() } }
            .onChange(of: scenePhase) {
                if scenePhase == .background { BackgroundRefresh.schedule() }
            }
            .alert(
                "Your notifications and alarms were reset",
                // The button ends it, by saving the defaults.
                isPresented: .constant(reminders.areDamaged)
            ) {
                Button("OK") { reminders.reset() }
            } message: {
                Text("They could not be read. Please choose them again in Settings.")
            }
    }
}
