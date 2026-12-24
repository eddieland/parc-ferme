import ParcFermeKit
import SwiftUI

/// Sets another start for one session, or goes back to the official one.
struct OwnStartView: View {
    let race: Race
    let session: Session
    /// Nil is the official start.
    let set: (Date?) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.timeZone) private var timeZone
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    @State private var start: Date
    @State private var hasFailed = false

    init(race: Race, session: Session, set: @escaping (Date?) throws -> Void) {
        self.race = race
        self.session = session
        self.set = set
        _start = State(initialValue: race.startToSet(for: session))
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    // Above the wheel, so that the way back is there without scrolling.
                    LabeledContent("Official time") { official }
                        .labeledContentStyle(.poster)
                    if session.own != nil {
                        Button("Use the official time") { save(nil) }
                            .buttonStyle(.posterOutline)
                    }
                    DatePicker("Start", selection: $start)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    PosterNote {
                        // A session can have begun late, so that such a time may be right.
                        if start <= .now {
                            Text("This time has passed. Nothing will remind you.")
                        } else {
                            Text(
                                """
                                The widgets, the notification, the alarm and your watch go by your time, until a \
                                different official one is published.
                                """)
                        }
                    }
                    .listRowSeparator(.hidden, edges: .bottom)
                }
                .posterRow(themes.theme.onScreen(in: colorScheme))
            }
            .posterTitle(String(localized: session.kind.name))
            .posterScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                // Glass can be brighter than the field, and the accent hard to read on it.
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") { save(start) }
                        .disabled(start == session.time.start)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        // Also for the buttons in the bar, which do not get it from the poster.
        .tint(themes.theme.onScreen(in: colorScheme).accent)
        // Outside that tint, which is for the theme's field and not for the system's alert.
        .alert("Your time was not saved", isPresented: $hasFailed) {
            Button("OK") { hasFailed = false }
        } message: {
            Text("The session still has the time it had before. Please try again.")
        }
        // With room for the first line below the wheel, which says that a time has passed.
        .presentationDetents([.fraction(0.65), .large])
        // Not the glass of a half-height sheet, through which the poster behind it makes the text hard to read.
        .presentationBackground(themes.theme.onScreen(in: colorScheme).field)
    }

    private var official: Text {
        if let own = session.own { return own.officialText(in: timeZone) }
        guard let start = session.time.start else { return Text("Not known yet") }
        return Text(start, format: Date.FormatStyle(timeZone: timeZone).weekday().month().day().hour().minute())
    }

    private func save(_ start: Date?) {
        do {
            try set(start)
            dismiss()
        } catch {
            hasFailed = true
        }
    }
}

/// Says that a time is the person's own. The pencil alone marks it where there is no room for words.
struct OwnTimeLabel: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "pencil")
                .imageScale(.small)
                .accessibilityHidden(true)
            Text("Your time")
        }
    }
}
