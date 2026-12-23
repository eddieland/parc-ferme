#if DEBUG
    import ParcFermeKit
    import SwiftUI
    import UserNotifications

    /// Tries things out on a device without waiting for a race. It is not in a release build.
    struct DebugSection: View {
        @Environment(ReminderModel.self) private var reminders

        var body: some View {
            Section {
                Button("Send a notification in 1 minute") { Task { await sendNotification() } }
                Button("Ring an alarm in 1 minute") { Task { await setAlarm() } }
                if let night = reminders.plan?.nights.first {
                    Button("Offer the next alarm in 1 minute") { Task { await sendOffer(night) } }
                }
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

        private func setAlarm() async {
            let alarms = SystemAlarms()
            await alarms.askPermission()
            alarms.cancel(SystemAlarms.debugID)
            try? await alarms.set(
                id: SystemAlarms.debugID, title: "Race in 15 minutes: Test Grand Prix", at: .now.addingTimeInterval(60))
            await reminders.sync()
        }

        /// The real offer for the next session at night, so that a yes sets its real alarm.
        private func sendOffer(_ night: NightSession) async {
            let system = SystemNotifications()
            await system.askPermission()
            try? await system.add(
                PlannedNotification(offer: [night], id: "debug offer", at: .now, in: .current, locale: .current),
                id: "debug offer", trigger: UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false))
        }
    }
#endif
