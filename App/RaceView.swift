import ParcFermeKit
import SwiftUI

/// One race weekend: every session where the viewer is, with the track's own time below it.
struct RaceView: View {
    let race: Race
    /// Of the whole season, so that only one session is the next one.
    let outlook: SessionOutlook

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(race.circuitName)
                        .font(.headline)
                    Text("\(race.locality), \(race.country)")
                    Text(race.isSprintWeekend ? "\(race.dateText()) · Sprint weekend" : race.dateText())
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
            ForEach(days, id: \.first?.id) { sessions in
                Section {
                    ForEach(sessions) { SessionRow(item: $0, venue: race.timeZone) }
                } header: {
                    sessions.first?.session.fullDayText()
                }
            }
        }
        .navigationTitle(race.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The sessions of each day.
    private var days: [[ScheduledSession]] {
        outlook.schedule(of: race).reduce(into: []) { days, item in
            let day = item.session.time.day(in: .current)
            if days.last?.first?.session.time.day(in: .current) == day {
                days[days.count - 1].append(item)
            } else {
                days.append([item])
            }
        }
    }
}

private struct SessionRow: View {
    let item: ScheduledSession
    let venue: TimeZone?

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
                item.session.timeText()
                    .fontWeight(.semibold)
                    .monospacedDigit()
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
            [night, trackTime].compactMap(\.self).reduce(item.description()) { Text("\($0), \($1)") })
    }

    private var night: String? { item.session.time.start?.nightName() }
    private var trackTime: String? { item.session.trackTimeText(at: venue) }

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
