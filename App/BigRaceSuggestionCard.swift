import ParcFermeKit
import SwiftUI

/// A question on the poster's field, below the news.
struct BigRaceSuggestionCard: View {
    let race: BigRace
    let start: Date

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.timeZone) private var timeZone
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(race.name)
                    .font(.headline)
                Text(start, format: Date.FormatStyle(timeZone: timeZone).weekday(.wide).month().day().hour().minute())
                    .monospacedDigit()
                    .quiet()
                Text("Would you like a reminder?")
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if textSize.isAccessibilitySize {
                stackedChoices
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { choices }
                        .fixedSize(horizontal: true, vertical: false)
                    stackedChoices
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private var stackedChoices: some View {
        VStack(alignment: .leading, spacing: 8) { choices }
    }

    private var choices: some View {
        Group {
            choice(.alarm)
            choice(.notification)
            choice(.off)
        }
        .buttonStyle(.posterOutline)
    }

    private func choice(_ reminder: BigRaceReminder) -> some View {
        Button(reminder.label) {
            reminders.setReminder(reminder, for: race, asksPermission: false)
        }
    }
}
