import ParcFermeKit
import SwiftUI

/// The starts that have moved, until the person has read it.
struct StartNewsSection: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        if let news = reminders.plan?.news, !news.isEmpty {
            PosterHeading(text: "The schedule has changed")
            ForEach(news) { news in
                NoteRow(title: news.title, text: news.text, name: news.title) { reminders.dismiss(news) }
            }
        }
    }
}

/// What there is to say about alarms now, above the season: what the app changed by itself, and the sessions at night
/// of the coming race weekend. It takes no space at any other time.
struct AlarmSection: View {
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        if let plan = reminders.plan {
            if !plan.changes.isEmpty {
                PosterHeading(text: "Your alarms have changed")
                ForEach(plan.changes) { change in
                    NoteRow(title: change.title, text: change.text, name: change.name) { reminders.dismiss(change) }
                }
            }
            let nights = plan.comingNights.filter { $0.answer != .declined }
            if !nights.isEmpty {
                PosterHeading(text: "While you sleep")
                if !plan.unset.isEmpty { AlarmPermissionRow() }
                ForEach(nights) { night in
                    if night.answer == .open {
                        OfferRow(night: night)
                    } else {
                        NavigationLink(value: HomeView.Screen.alarm(night.session)) {
                            AlarmRow(item: AlarmItem(night, in: plan))
                        }
                    }
                }
            }
        }
    }
}

/// Something to read once.
private struct NoteRow: View {
    let title: String
    let text: String
    /// What it is about, for VoiceOver.
    let name: String
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(text)
                .font(.subheadline)
            Button("OK", action: dismiss)
                .buttonStyle(.poster)
                .accessibilityLabel("OK, \(name)")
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
            Button {
                Task { await reminders.setAlarms(like: night.session) }
            } label: {
                Text("Set one for every \(night.kind.group.inSentence) at night this season")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .foregroundStyle(.tint)
        }
        // Without a style, a tap anywhere in the row would press every button.
        .buttonStyle(.borderless)
    }

    @ViewBuilder private var buttons: some View {
        Button("Set alarm") { Task { await reminders.setAlarms(for: [night.session]) } }
            .buttonStyle(.poster)
            .accessibilityLabel("Set alarm, \(night.name)")
        Button("No alarm") { Task { await reminders.removeAlarms(for: [night.session]) } }
            .buttonStyle(.posterOutline)
            .accessibilityLabel("No alarm, \(night.name)")
    }
}
