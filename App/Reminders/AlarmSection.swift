import ParcFermeKit
import SwiftUI

/// What there is to say about alarms now, above the season: what the app changed by itself, and the sessions at night
/// of the coming race weekend. It takes no space at any other time.
struct AlarmSection: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        if let plan = reminders.plan {
            if !plan.changes.isEmpty {
                Section("Your alarms have changed") {
                    ForEach(plan.changes) { ChangeRow(change: $0) }
                }
            }
            let nights = plan.comingNights.filter { $0.answer != .declined }
            if !nights.isEmpty {
                Section("While you sleep") {
                    if !plan.unset.isEmpty { AlarmPermissionRow() }
                    ForEach(nights) { night in
                        if night.answer == .open {
                            OfferRow(night: night)
                        } else {
                            NavigationLink {
                                AlarmView(session: night.session)
                            } label: {
                                AlarmRow(item: AlarmItem(night, in: plan))
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct ChangeRow: View {
    let change: AlarmChange

    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(change.title)
                .font(.headline)
            Text(change.text)
                .font(.subheadline)
            Button("OK") { reminders.dismiss(change) }
                .buttonStyle(.bordered)
                .accessibilityLabel("OK, \(change.name)")
        }
    }
}

/// Asks about one alarm.
private struct OfferRow: View {
    let night: NightSession

    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AlarmRow(item: AlarmItem(night, in: nil))
            ViewThatFits(in: .horizontal) {
                HStack { buttons }
                VStack(alignment: .leading) { buttons }
            }
            Button("Set one for every \(night.kind.group.inSentence) at night this season") {
                Task { await reminders.setAlarms(like: night.session) }
            }
            .font(.subheadline)
        }
        // Without a style, a tap anywhere in the row would press every button.
        .buttonStyle(.borderless)
    }

    @ViewBuilder private var buttons: some View {
        Button("Set alarm") { Task { await reminders.setAlarms(for: [night.session]) } }
            .bold()
            .buttonStyle(.bordered)
            .accessibilityLabel("Set alarm, \(night.name)")
        Button("No alarm") { Task { await reminders.removeAlarms(for: [night.session]) } }
            .buttonStyle(.bordered)
            .accessibilityLabel("No alarm, \(night.name)")
    }
}
