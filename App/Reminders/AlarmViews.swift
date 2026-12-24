import ParcFermeKit
import SwiftUI

/// A session with its alarm, or with the one it could have.
struct AlarmItem: Identifiable {
    enum State {
        case open, set, failed
    }

    let session: SessionReference
    let name: String
    let isConfirmed: Bool
    let isOwn: Bool
    let start: Date
    let ringsAt: Date
    let state: State

    var id: SessionReference { session }

    init(_ alarm: SessionAlarm, state: State) {
        session = alarm.session
        name = alarm.name
        isConfirmed = alarm.isConfirmed
        isOwn = alarm.isOwn
        start = alarm.start
        ringsAt = alarm.fireDate
        self.state = state
    }

    init(_ night: NightSession, in plan: ReminderPlan?) {
        session = night.session
        name = night.name
        isConfirmed = night.isConfirmed
        isOwn = night.isOwn
        start = night.start
        ringsAt = night.ringsAt
        state =
            if night.answer != .yes {
                .open
            } else if plan?.unset.contains(where: { $0.session == night.session }) == true {
                .failed
            } else {
                .set
            }
    }
}

extension ReminderPlan {
    var items: [AlarmItem] {
        let wanted = (alarms.map { AlarmItem($0, state: .set) } + unset.map { AlarmItem($0, state: .failed) })
        let others = nights.filter { $0.answer != .yes }.map { AlarmItem($0, in: self) }
        return (wanted + others).sorted { $0.start < $1.start }
    }
}

/// Which session it is, in which night, and when the alarm rings.
struct AlarmRow: View {
    let item: AlarmItem

    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.name)
                .font(.headline)
            Text(item.start.nightText(in: reminders.timeZone))
                .fixedSize(horizontal: false, vertical: true)
            if item.isOwn { OwnTimeLabel() }
            if !item.isConfirmed {
                Text("The race is not confirmed.").quiet()
            }
            switch item.state {
            case .open: Text("The alarm would ring at \(ring).").quiet()
            case .set: Label("Rings at \(ring)", systemImage: "alarm").foregroundStyle(.tint)
            case .failed: Label("The alarm could not be set", systemImage: "exclamationmark.triangle")
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private var ring: String { item.ringsAt.ringText(before: item.start, in: reminders.timeZone) }
}

/// Says why an alarm that has a yes is not set.
struct AlarmPermissionRow: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        if reminders.alarmPermission == .notAsked {
            // The app was closed before iOS had an answer, or its settings came from another iPhone.
            VStack(alignment: .leading, spacing: 8) {
                Label("iOS has not allowed alarms yet, so none can ring.", systemImage: "exclamationmark.triangle")
                Button("Allow alarms") { Task { await reminders.askForAlarms() } }
            }
        } else if reminders.alarmPermission == .refused {
            PermissionRow(
                text: reminders.plan?.isUnsetNotified == true
                    ? "Alarms are off for this app. You get a notification instead, which may not wake you."
                    : "Alarms are off for this app, so none can ring.",
                url: UIApplication.openSettingsURLString)
        } else {
            Text("iOS did not take every alarm. The app tries again each time you open it.")
        }
    }
}

/// The alarm part of the settings.
struct AlarmSettingsSection: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        Section {
            Toggle(
                "Offer an alarm",
                isOn: Binding(
                    get: { reminders.settings.offersAlarms },
                    set: { offers in reminders.change { $0.offersAlarms = offers } }))
            if reminders.settings.offersAlarms {
                Toggle(
                    "Also ask on the evening before",
                    isOn: Binding(
                        get: { reminders.settings.offersInEvening }, set: { reminders.setOffersInEvening($0) }))
                if reminders.settings.offersInEvening, reminders.permission == .refused {
                    PermissionRow(
                        text: "Notifications are off for this app, so it can only ask when you open it.",
                        url: UIApplication.openNotificationSettingsURLString)
                }
            }
            LeadPicker(
                title: "Alarms ring",
                lead: Binding(
                    get: { reminders.settings.alarmLead }, set: { lead in reminders.change { $0.alarmLead = lead } }))
            if reminders.plan?.unset.isEmpty == false { AlarmPermissionRow() }
            NavigationLink {
                AlarmList()
            } label: {
                LabeledContent("Alarms") {
                    if let plan = reminders.plan { Text("\(plan.alarms.count) set") }
                }
            }
        } header: {
            Text("When you are asleep")
        } footer: {
            Text(
                """
                An alarm rings through silent mode and a Focus. The app offers one in the week before a session that \
                you follow, and never sets one without a yes. If a race moves or is cancelled, its alarm follows. The \
                app then tells you when you open it, and with a notification if you allow them.
                """)
        }
    }
}

/// Every alarm that is set, and the sessions that could have one.
struct AlarmList: View {
    @Environment(ReminderModel.self) private var reminders
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let items = reminders.plan?.items ?? []
        List {
            Group {
                if !reminders.settings.rules.isEmpty {
                    PosterHeading(text: "For the whole season")
                    ForEach(reminders.settings.rules.sorted { $0.id < $1.id }) { rule in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Every \(rule.group.inSentence) at night, \(String(rule.year))")
                            Button("Stop", role: .destructive) { reminders.change { $0.remove(rule) } }
                                .buttonStyle(.posterOutline)
                                .accessibilityLabel("Stop alarms for every \(rule.group.inSentence)")
                        }
                    }
                }
                section("Alarms", items.filter { $0.state == .set })
                section("Not set", items.filter { $0.state == .failed })
                section("At night, without an alarm", items.filter { $0.state == .open })
            }
            .posterRow(themes.theme.onScreen(in: colorScheme))
        }
        .overlay {
            if reminders.settings.rules.isEmpty, reminders.plan == nil {
                if reminders.isUnplanned {
                    ContentUnavailableView(
                        "The alarms could not be read", systemImage: "alarm",
                        description: Text("Close the app and open it again."))
                } else {
                    ProgressView("Looking for sessions at night")
                }
            } else if reminders.settings.rules.isEmpty, items.isEmpty {
                ContentUnavailableView(
                    "No alarms", systemImage: "alarm",
                    description: Text("No session that you follow is at night."))
            }
        }
        .posterTitle(String(localized: "Alarms"))
        .posterScreen()
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ items: [AlarmItem]) -> some View {
        if !items.isEmpty {
            PosterHeading(text: title)
            ForEach(items) { item in
                NavigationLink {
                    AlarmView(session: item.session)
                } label: {
                    AlarmRow(item: item)
                }
            }
        }
    }
}

/// One session's alarm: set, change or remove it.
struct AlarmView: View {
    let session: SessionReference

    @Environment(ReminderModel.self) private var reminders
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        List {
            Group {
                if let item = reminders.plan?.items.first(where: { $0.session == session }) {
                    AlarmRow(item: item)
                    if item.state == .failed { AlarmPermissionRow().buttonStyle(.posterOutline) }
                    if item.state == .open {
                        Button("Set alarm") { Task { await reminders.setAlarms(for: [session]) } }
                            .buttonStyle(.poster)
                    } else {
                        LeadPicker(title: "Rings", lead: lead)
                        Button("Remove alarm", role: .destructive) {
                            Task { await reminders.removeAlarms(for: [session]) }
                        }
                        .buttonStyle(.posterOutline)
                    }
                } else {
                    Text("This session has no alarm.")
                }
            }
            .posterRow(themes.theme.onScreen(in: colorScheme))
        }
        .posterTitle(String(localized: session.kind.name))
        .posterScreen()
    }

    private var lead: Binding<Int> {
        Binding {
            reminders.settings.ownLead(for: session) ?? reminders.plan?.alarmLeads[session]
                ?? reminders.settings.alarmLead
        } set: { lead in
            reminders.change { $0.answer(true, for: session, lead: lead) }
        }
    }
}
