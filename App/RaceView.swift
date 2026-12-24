import ParcFermeKit
import SwiftUI

/// One race weekend: every session where the viewer is, with the track's own time below it.
struct RaceView: View {
    let race: Race
    /// Of the whole season, so that only one session is the next one.
    let outlook: SessionOutlook
    /// Sets a start that the person has chosen, or goes back to the official one with nil.
    let setStart: (Date?, SessionKind) throws -> Void

    @Environment(\.timeZone) private var timeZone
    /// The session whose start the person is about to set.
    @State private var edited: Edit?

    /// It keeps what the person saw when they tapped. A new calendar can come while the sheet is open, and then the
    /// app has to tell them.
    private struct Edit: Identifiable {
        let race: Race
        let session: Session
        let set: (Date?) throws -> Void

        var id: Session.ID { session.id }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(race.circuitName)
                        .font(.headline)
                    Text("\(race.locality), \(race.country)")
                    if race.isSprintWeekend {
                        Text("\(race.dateText(in: timeZone)) · Sprint weekend")
                    } else {
                        Text(race.dateText(in: timeZone))
                    }
                }
                .accessibilityElement(children: .combine)
                switch race.status {
                case .scheduled: EmptyView()
                case .notConfirmed:
                    Label("This race is not confirmed.", systemImage: "questionmark.circle")
                case .cancelled:
                    Label("This race is cancelled.", systemImage: "xmark.circle")
                }
                if let note = race.note, race.status != .cancelled, !race.isOver(at: outlook.now) {
                    Text(note)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(outlook.days(of: race, in: timeZone), id: \.first?.id) { sessions in
                Section {
                    ForEach(sessions) { item in
                        let row = SessionRow(item: item, venue: race.timeZone)
                        if race.canSetStart(of: item.session, at: outlook.now) {
                            Button {
                                let (session, setStart) = (item.session, setStart)
                                edited = Edit(race: race, session: session) { try setStart($0, session.kind) }
                            } label: {
                                row
                            }
                            .foregroundStyle(.primary)
                            .accessibilityHint("Sets another start")
                        } else {
                            row
                        }
                    }
                } header: {
                    sessions.first?.session.fullDayText(in: timeZone)
                }
            }
            if race.sessions.contains(where: { race.canSetStart(of: $0, at: outlook.now) }) {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        outlook.lastCheck
                        Text("Is a time wrong? Tap the session to set your own.")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .sheet(item: $edited) { OwnStartView(race: $0.race, session: $0.session, set: $0.set) }
        .navigationTitle(race.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SessionRow: View {
    let item: ScheduledSession
    let venue: TimeZone?

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.session.kind.name)
                    .fontWeight(.semibold)
                stateText
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                item.timeText(in: timeZone)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                if let official {
                    // The pencil is beside the time already.
                    Text("Your time")
                        .font(.subheadline)
                    official
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                }
                if let night {
                    NightLabel(night: night)
                        .font(.subheadline)
                }
                if let trackTime {
                    Text(trackTime)
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .foregroundStyle(item.state == .over ? .secondary : .primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [official, night.map { Text($0) }, trackTime.map { Text($0) }].compactMap(\.self)
                .reduce(item.description(in: timeZone)) { Text("\($0), \($1)") })
    }

    /// The official time, below one that the person has set.
    private var official: Text? {
        item.session.own.map { Text("Official: \($0.officialText(in: timeZone, beside: item.session))") }
    }

    private var night: String? { item.session.time.start?.nightName(in: timeZone) }
    private var trackTime: LocalizedStringResource? { item.session.trackTimeText(at: venue, in: timeZone) }

    @ViewBuilder private var stateText: some View {
        switch item.state {
        case .underWay: Text("Under way")
        case .next: Text("Next")
        case .over, .later: EmptyView()
        }
    }
}

/// The night that a session before dawn belongs to. Not a `Label`: in a list its icon gets a column of its own.
struct NightLabel: View {
    let night: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "moon.fill")
                .imageScale(.small)
                .accessibilityHidden(true)
            Text(night)
        }
    }
}
