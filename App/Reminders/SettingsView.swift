import ParcFermeKit
import SwiftUI
import WidgetKit

/// What the app may send, for which sessions, and when.
struct SettingsView: View {
    var bigRaceChoicesChanged: (() -> Void)?

    @Environment(ReminderModel.self) private var reminders
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        List {
            Group {
                NotificationSection()
                PosterHeading(text: "Sessions")
                ForEach(SessionGroup.allCases, id: \.self) { group in
                    Toggle(group.name, isOn: isFollowed(group))
                }
                WakingHoursSection()
                AlarmSettingsSection()
                BigRaceSection(choicesChanged: bigRaceChoicesChanged)
                ResultsSection()
                #if DEBUG
                    DebugSection()
                #endif
            }
            .posterRow(themes.theme.onScreen(in: colorScheme))
        }
        .posterTitle(String(localized: "Settings"))
        .posterScreen()
    }

    private func isFollowed(_ group: SessionGroup) -> Binding<Bool> {
        Binding {
            reminders.settings.followed.contains(group)
        } set: { isOn in
            reminders.change { settings in
                if isOn { settings.followed.insert(group) } else { settings.followed.remove(group) }
            }
        }
    }
}

private struct NotificationSection: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        PosterHeading(text: "Notifications")
        Toggle(
            "Notify me before a session",
            isOn: Binding(get: { reminders.settings.notifies }, set: { reminders.setNotifies($0) }))
        if reminders.settings.notifies {
            NotificationPermissionRow()
        }
        // A reminder for a big race comes at this time too, and does not need the switch.
        if reminders.settings.notifies || reminders.settings.notifies(ofAnyOf: BigRaceStore.shared.races, at: .now) {
            LeadPicker(
                title: "When",
                lead: Binding(
                    get: { reminders.settings.lead }, set: { lead in reminders.change { $0.lead = lead } }))
        }
        if reminders.settings.notifies, reminders.permission == .allowed {
            PosterNote { PlannedText(plan: reminders.plan) }
        }
    }
}

private struct BigRaceSection: View {
    let choicesChanged: (() -> Void)?

    @Environment(ReminderModel.self) private var reminders
    @State private var isOn = BigRaceStore.shared.isOn
    @State private var followed = BigRaceStore.shared.followed

    var body: some View {
        PosterHeading(text: "Weeks without a Grand Prix")
        // Each change is noticed on its own row: a list may not have made a note below it yet.
        Toggle("Great races of other series", isOn: $isOn)
            .onChange(of: isOn) {
                BigRaceStore.shared.isOn = isOn
                apply()
            }
        NavigationLink("Which races", value: HomeView.Screen.bigRaces)
        PosterNote {
            Text(
                """
                The widgets, the watch and the app then count down to a race such as Le Mans. A Grand Prix always \
                comes first. When this is off, no reminder for these races comes either.
                """)
        }
        Toggle(
            "Suggest reminders for great races",
            isOn: Binding(
                get: { reminders.settings.suggestsBigRaceReminders },
                set: { shows in reminders.change { $0.suggestsBigRaceReminders = shows } })
        )
        .disabled(!isOn)
        Toggle(
            "Send suggestions as notifications",
            isOn: Binding(
                get: { reminders.settings.notifiesOfBigRaceSuggestions },
                set: { sends in reminders.change { $0.notifiesOfBigRaceSuggestions = sends } })
        )
        .disabled(!isOn)
        PosterNote {
            Text("A suggestion notification comes during waking hours, if iOS already allows notifications.")
        }
        Toggle("World Endurance Championship", isOn: follows(.wec))
            // Its races are among the great ones, and none of those shows then.
            .disabled(!isOn)
            .onChange(of: followed) {
                BigRaceStore.shared.followed = followed
                apply()
            }
        if isOn, followed.contains(.wec) {
            NavigationLink("The season", value: HomeView.Screen.series(.wec))
        }
        PosterNote {
            Text(
                """
                Follow its whole season, and not only Le Mans. Choose WEC on the first screen to see its calendar. \
                In the week of a Grand Prix, the widgets and the watch still show only the Grand Prix.
                """)
        }
    }

    private func follows(_ series: BigRace.Series) -> Binding<Bool> {
        Binding {
            followed.contains(series)
        } set: { follows in
            if follows { followed.insert(series) } else { followed.remove(series) }
        }
    }

    /// Brings the widgets, the watch and the reminders in line with what was chosen.
    private func apply() {
        choicesChanged?()
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            await WatchLink.shared.send()
            await reminders.sync()
        }
    }
}

private struct ResultsSection: View {
    @Environment(StandingsModel.self) private var standings

    var body: some View {
        PosterHeading(text: "Results")
        Toggle(
            "Always show results",
            isOn: Binding(get: { standings.showsResults }, set: { standings.setShowsResults($0) }))
        PosterNote {
            Text(
                """
                When this is off, the standings stay as they were before a race or a Sprint, in the widgets and on \
                the watch too, until you show its result.
                """)
        }
    }
}

/// How far ahead the notifications are planned, and what keeps them going.
private struct PlannedText: View {
    let plan: ReminderPlan?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let plan {
                if let last = plan.notifications.last?.fireDate {
                    Text(
                        """
                        ^[\(plan.notifications.count) notification](inflect: true) planned, up to \
                        \(last, format: .dateTime.day().month().year()).
                        """)
                } else {
                    Text("No session to notify you about is planned now.")
                }
            }
            Text("A notification can also tell you when a session of the next seven days has moved.")
            if UIApplication.shared.backgroundRefreshStatus != .available {
                Text("Background App Refresh is off, so a changed time only arrives when you open the app.")
            }
        }
    }
}

/// What is missing before a notification can come. Nothing if they are allowed.
struct NotificationPermissionRow: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        if reminders.permission == .refused {
            PermissionRow(
                text: "Notifications are off for this app, so none can come.",
                url: UIApplication.openNotificationSettingsURLString)
        } else if reminders.permission == .notAsked {
            // Behind iOS's question, or because the app was closed before there was an answer, or because the settings
            // came from another iPhone.
            VStack(alignment: .leading, spacing: 8) {
                Label(
                    "iOS has not allowed notifications yet, so none can come.",
                    systemImage: "exclamationmark.triangle")
                Button("Allow notifications") { reminders.askToNotify() }
                    .buttonStyle(.posterOutline)
            }
        }
    }
}

/// Says that iOS stands in the way, with the way out.
struct PermissionRow: View {
    let text: LocalizedStringKey
    let url: String

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(text, systemImage: "exclamationmark.triangle")
            Button("Turn on in iOS Settings") {
                if let url = URL(string: url) { openURL(url) }
            }
            .buttonStyle(.posterOutline)
        }
    }
}

private struct WakingHoursSection: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        PosterHeading(text: "When you are awake")
        ClockPicker(title: "From", minutes: hour(\.start))
        ClockPicker(title: "To", minutes: hour(\.end))
        PosterNote {
            Text("For a session outside these hours the app can set an alarm. Notifications come at any time.")
        }
    }

    private func hour(_ key: any WritableKeyPath<WakingHours, Int> & Sendable) -> Binding<Int> {
        Binding {
            reminders.settings.wakingHours[keyPath: key]
        } set: { minutes in
            reminders.change { $0.wakingHours[keyPath: key] = minutes }
        }
    }
}

/// Picks a time on the clock, which belongs to no date and no time zone.
private struct ClockPicker: View {
    let title: LocalizedStringKey
    @Binding var minutes: Int

    var body: some View {
        DatePicker(title, selection: date, displayedComponents: .hourAndMinute)
            // In UTC every day has all its hours, so that no time is missing where the clocks change.
            .environment(\.timeZone, .gmt)
    }

    private var date: Binding<Date> {
        Binding {
            Date(timeIntervalSinceReferenceDate: Double(minutes) * 60)
        } set: { date in
            let day = 24 * 60
            let total = Int((date.timeIntervalSinceReferenceDate / 60).rounded(.down))
            minutes = ((total % day) + day) % day
        }
    }
}

#Preview {
    NavigationStack { SettingsView() }
        .environment(ReminderModel())
        .environment(StandingsModel())
        .environment(ThemeModel())
}
