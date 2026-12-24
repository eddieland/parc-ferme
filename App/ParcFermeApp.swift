import SwiftUI

@main
struct ParcFermeApp: App {
    @State private var themes = ThemeModel()
    @State private var reminders: ReminderModel

    init() {
        let reminders = ReminderModel()
        self.reminders = reminders
        // Before the launch ends, or iOS does not pass on the notification that started the app.
        NotificationHandler.shared.start(reminders)
        WatchLink.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(themes)
                .environment(reminders)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            await BackgroundRefresh.run(reminders)
        }
    }
}
