import SwiftUI

@main
struct ParcFermeApp: App {
    @State private var themes = ThemeModel()
    @State private var reminders: ReminderModel
    @State private var standings: StandingsModel

    init() {
        let standings = StandingsModel()
        self.standings = standings
        let reminders = ReminderModel()
        self.reminders = reminders
        // Before the launch ends, or iOS does not pass on the notification that started the app.
        NotificationHandler.shared.start(reminders)
        WatchLink.shared.start(standings)
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(themes)
                .environment(reminders)
                .environment(standings)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            await BackgroundRefresh.run(reminders)
        }
    }
}
