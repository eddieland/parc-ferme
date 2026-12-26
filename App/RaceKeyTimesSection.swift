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
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if date > now {
            Menu {
                Picker("Remind me", selection: selection) {
                    bigRaceReminderOptions()
                }
                .pickerStyle(.inline)
            } label: {
                // A button centres text that wraps.
                row
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel(Text(keyTime.title))
            .accessibilityValue(Text("\(Text(choice.label)), \(moment)"))
        } else {
            details.accessibilityElement(children: .combine)
        }
    }

    /// Not the poster's facts: their value takes half the width, and here the longer text is on the left.
    private var row: some View {
        let isLarge = textSize.isAccessibilitySize
        let layout =
            isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .center))
        return layout {
            details
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Text(choice.label)
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .fontWeight(.semibold)
            .foregroundStyle(.tint)
            .fixedSize(horizontal: !isLarge, vertical: true)
        }
    }

    /// The race's date is above, so the day of the week is enough.
    private var moment: String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).hour().minute()
        style.timeZone = timeZone
        return date.formatted(style)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(keyTime.title)
                .font(.body.weight(.semibold))
            Text(moment)
                .font(.subheadline)
                .monospacedDigit()
                .quiet()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var choice: BigRaceReminder { selection.wrappedValue ?? .off }

    private var selection: Binding<BigRaceReminder?> {
        Binding {
            reminders.settings.reminderChoice(for: race, keyTime: keyTime)
        } set: { reminder in
            if let reminder { reminders.setReminder(reminder, for: race, keyTime: keyTime) }
        }
    }
}

@ViewBuilder func bigRaceReminderOptions() -> some View {
    Text(BigRaceReminder.off.label).tag(BigRaceReminder.off)
    Text(BigRaceReminder.notification.label).tag(BigRaceReminder.notification)
    Text(BigRaceReminder.alarm.label).tag(BigRaceReminder.alarm)
}

extension BigRaceReminder {
    var label: LocalizedStringKey {
        switch self {
        case .off: "No"
        case .notification: "Notification"
        case .alarm: "Alarm"
        }
    }
}
