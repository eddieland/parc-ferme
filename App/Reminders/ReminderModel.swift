import ParcFermeKit
import SwiftUI
import os

/// The reminder settings for the app's views. Saves each change and brings what iOS holds in line with it.
@Observable @MainActor
final class ReminderModel {
    private(set) var settings = ReminderSettings()
    /// Nil until the first sync, and until the next one after notifications are turned on or off.
    private(set) var plan: ReminderPlan?
    /// Nil until the first sync.
    private(set) var permission: ReminderPermission?
    /// iOS is showing its question now.
    private(set) var isAsking = false
    /// The saved settings are damaged. Until the person has read that, what is pending stays as it is.
    private(set) var areDamaged = false

    private let store: ReminderStore
    private let system = SystemNotifications()
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "reminders")
    private var isLoaded = false
    private var running: Task<Void, Never>?
    private var isOutdated = false

    init(store: ReminderStore = .shared) {
        self.store = store
        load()
    }

    /// Whether this process may touch what iOS holds: not when it only hosts the tests.
    private static let isLive = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil

    func change(_ edit: (inout ReminderSettings) -> Void) {
        load()
        let old = settings
        edit(&settings)
        do {
            try store.save(settings)
            isLoaded = true
            areDamaged = false
        } catch {
            // The screen then shows what counts.
            settings = old
            log.error("The settings were not saved: \(error)")
        }
        Task { await sync() }
    }

    /// Goes back to the defaults, because nothing can bring damaged settings back.
    func reset() { change { $0 = ReminderSettings() } }

    /// Turns notifications on or off. iOS asks for permission the first time they are turned on, and never before.
    func setNotifies(_ notifies: Bool) {
        change { $0.notifies = notifies }
        // The old plan is empty, which would read as if there were nothing to plan.
        plan = nil
        if notifies { askPermission() }
    }

    func askPermission() {
        guard Self.isLive, !isAsking else { return }
        isAsking = true
        Task {
            await system.askPermission()
            isAsking = false
            await sync()
        }
    }

    /// Plans again. Any number can ask at once: they share one run, or wait for one more if something has changed.
    func sync() async {
        isOutdated = true
        if let running { return await running.value }
        let task = Task {
            while isOutdated {
                isOutdated = false
                await syncOnce()
            }
            running = nil
        }
        running = task
        await task.value
    }

    private func syncOnce() async {
        guard Self.isLive else { return }
        load()
        do {
            // Before the first unlock after a restart, the files cannot be read. All that is pending then stays as it is.
            guard let season = try SeasonStore.shared.readableSeason(at: .now) else { return }
            plan = try await ReminderSync(store: store, system: system)
                .run(season: season, now: .now, timeZone: .current)
        } catch {
            log.error("The reminders were not planned: \(error)")
        }
        permission = await system.permission()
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

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in sync() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) {
                _ in sync()
            }
            .onChange(of: scenePhase) {
                if scenePhase == .background { BackgroundRefresh.schedule() }
            }
            .alert(
                "Your notification settings were reset",
                // The button ends it, by saving the defaults.
                isPresented: Binding(get: { reminders.areDamaged }, set: { _ in })
            ) {
                Button("OK") { reminders.reset() }
            } message: {
                Text("They could not be read. Please choose them again in Settings.")
            }
    }

    private func sync() { Task { await reminders.sync() } }
}
