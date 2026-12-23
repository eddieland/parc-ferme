#if DEBUG
    import SwiftUI
    import UserNotifications

    /// Tries things out on a device without waiting for a race. It is not in a release build.
    struct DebugSection: View {
        @Environment(ReminderModel.self) private var reminders

        var body: some View {
            Section {
                Button("Send a notification in 1 minute") { Task { await sendNotification() } }
                Button("Run the background refresh now") { Task { await BackgroundRefresh.run(reminders) } }
            } header: {
                Text("Debug build only")
            }
        }

        private func sendNotification() async {
            await SystemNotifications().askPermission()
            let content = UNMutableNotificationContent()
            content.title = "Race in 15 minutes"
            content.body = "Test Grand Prix"
            content.sound = .default
            // Without the plan's prefix in its ID, so that planning again leaves it alone.
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(
                    identifier: "debug", content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)))
        }
    }
#endif
