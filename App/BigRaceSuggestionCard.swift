import ParcFermeKit
import SwiftUI

/// A question on the poster's field, under the race it is for or below the news.
struct BigRaceSuggestionCard: View {
    let race: BigRace
    let start: Date
    let showsRace: Bool

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.timeZone) private var timeZone
    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            question
                .fixedSize(horizontal: false, vertical: true)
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
        .padding(.vertical, showsRace ? 4 : 0)
    }

    @ViewBuilder private var question: some View {
        if showsRace {
            VStack(alignment: .leading, spacing: 2) {
                Text(race.name)
                    .font(.headline)
                Text(start, format: Date.FormatStyle(timeZone: timeZone).weekday(.wide).month().day().hour().minute())
                    .monospacedDigit()
                    .quiet()
                Text("Would you like a reminder?")
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("Would you like a reminder?")
                .accessibilityLabel("Would you like a reminder for \(race.name)?")
        }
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
        .accessibilityLabel(Text("\(Text(reminder.label)), \(race.name)"))
    }
}
