import ParcFermeKit
import SwiftUI

struct RaceKeyTimesSection: View {
    let race: BigRace
    let now: Date
    let timeZone: TimeZone

    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        if race.keyTimeDate(for: .start) != nil {
            PosterHeading(text: "Key times")
            ForEach(RaceKeyTime.allCases, id: \.self) { keyTime in
                if let date = race.keyTimeDate(for: keyTime) {
                    RaceKeyTimeRow(race: race, keyTime: keyTime, date: date, now: now, timeZone: timeZone)
                }
            }
            if RaceKeyTime.allCases.contains(where: { reminders.plan?.isUnset(race, keyTime: $0) == true }) {
                AlarmPermissionRow()
            }
            if RaceKeyTime.allCases.contains(where: { reminders.plan?.isWaiting(race, keyTime: $0) == true }) {
                PosterNote { Text("iOS has no room for more notifications now. Open the app closer to the race.") }
            }
            if RaceKeyTime.allCases.contains(where: { keyTime in
                reminders.settings.reminder(for: race, keyTime: keyTime) == .notification
                    && race.keyTimeDate(for: keyTime).map { $0 > now } == true
            }) {
                NotificationPermissionRow()
            }
        }
    }
}

private struct RaceKeyTimeRow: View {
    let race: BigRace
    let keyTime: RaceKeyTime
    let date: Date
    let now: Date
    let timeZone: TimeZone

    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        if date > now {
            Menu {
                Picker("Remind me", selection: selection) {
                    bigRaceReminderOptions()
                }
                .pickerStyle(.inline)
            } label: {
                LabeledContent {
                    Label(selection.wrappedValue.label, systemImage: "chevron.up.chevron.down")
                        .foregroundStyle(.tint)
                } label: {
                    details
                }
                .labeledContentStyle(.poster)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityLabel(Text(keyTime.title))
            .accessibilityValue(Text("\(Text(selection.wrappedValue.label)), \(date.nightText(in: timeZone))"))
        } else {
            details.accessibilityElement(children: .combine)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(keyTime.title)
                .font(.body.weight(.semibold))
            Text(date.nightText(in: timeZone))
                .font(.subheadline)
                .monospacedDigit()
                .quiet()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var selection: Binding<BigRaceReminder> {
        Binding {
            reminders.settings.reminder(for: race, keyTime: keyTime)
        } set: { reminder in
            reminders.setReminder(reminder, for: race, keyTime: keyTime)
        }
    }
}

@ViewBuilder func bigRaceReminderOptions() -> some View {
    Text(BigRaceReminder.off.label).tag(BigRaceReminder.off)
    Text(BigRaceReminder.notification.label).tag(BigRaceReminder.notification)
    Text(BigRaceReminder.alarm.label).tag(BigRaceReminder.alarm)
}

extension BigRaceReminder {
    fileprivate var label: LocalizedStringKey {
        switch self {
        case .off: "No"
        case .notification: "Notification"
        case .alarm: "Alarm"
        }
    }
}
