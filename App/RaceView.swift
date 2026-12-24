import ParcFermeKit
import SwiftUI

/// One race weekend: every session where the viewer is, with the track's own time below it.
struct RaceView: View {
    let race: Race
    /// Of the whole season, so that only one session is the next one.
    let outlook: SessionOutlook
    /// Sets a start that the person has chosen, or goes back to the official one with nil.
    let setStart: (Date?, SessionKind) throws -> Void

    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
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
        let theme = themes.theme.onScreen(in: colorScheme)
        List {
            Group {
                RaceHeader(race: race, outlook: outlook, theme: theme)
                ForEach(outlook.days(of: race, in: timeZone), id: \.first?.id) { sessions in
                    DayRow(day: sessions.first?.session, theme: theme) {
                        ForEach(sessions) { row(for: $0, theme: theme) }
                    }
                }
                if race.sessions.contains(where: { race.canSetStart(of: $0, at: outlook.now) }) {
                    VStack(alignment: .leading, spacing: 4) {
                        outlook.lastCheck
                        Text("Is a time wrong? Tap the session to set your own.")
                    }
                    .font(.footnote)
                    .quiet()
                }
            }
            .posterRow(theme)
            // Each day has a rule of its own.
            .listRowSeparator(.hidden)
        }
        .posterTitle(race.name)
        .posterScreen()
        // Outside the poster, so that the sheet keeps the system's colours.
        .sheet(item: $edited) { OwnStartView(race: $0.race, session: $0.session, set: $0.set) }
    }

    @ViewBuilder
    private func row(for item: ScheduledSession, theme: Theme) -> some View {
        // One row stands out: the session that is on, or else the next one.
        let isMarked = item.state == .underWay || item.state == .next && !outlook.isUnderWay
        let row = SessionRow(item: item, venue: race.timeZone, theme: theme, isMarked: isMarked)
        if race.canSetStart(of: item.session, at: outlook.now) {
            Button {
                let (session, setStart) = (item.session, setStart)
                edited = Edit(race: race, session: session) { try setStart($0, session.kind) }
            } label: {
                row
            }
            // Without a style, a tap anywhere in the day would press every button.
            .buttonStyle(.plain)
            .accessibilityHint("Sets another start")
        } else {
            row
        }
    }
}

/// When and where the race is, with the car as far out of its sheet as it is now.
private struct RaceHeader: View {
    let race: Race
    let outlook: SessionOutlook
    let theme: Theme

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if race.isSprintWeekend {
                        Text("\(race.dateText(in: timeZone)) · Sprint weekend")
                    } else {
                        Text(race.dateText(in: timeZone))
                    }
                }
                .font(.title3.bold())
                .foregroundStyle(theme.accent)
                PosterName(race.locality)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        CountryFlag(race.country, height: 44)
                            .padding(.vertical, 10)
                        Text(race.circuitName)
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(race.country)
                            .font(.subheadline)
                            .quiet()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Large text needs the room: a circuit can have a long word in its name.
                    if textSize < .xxLarge {
                        PosterCar(theme: theme, stage: stage)
                            .frame(width: 176)
                            .padding(.trailing, -6)
                            // The disc is higher than the car, and must not touch the town.
                            .padding(.top, 14)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            Group {
                switch race.status {
                case .scheduled: EmptyView()
                case .notConfirmed:
                    Label("This race is not confirmed.", systemImage: "questionmark.circle")
                case .cancelled:
                    Label("This race is cancelled.", systemImage: "xmark.circle")
                }
                if let note = race.note, race.status != .cancelled, !race.isOver(at: outlook.now) {
                    Text(note)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 12)
        }
        .padding(.bottom, 6)
    }

    /// The widgets' rule for the race that is next. Any other has its car still covered, or out if it was held.
    private var stage: CoverStage {
        guard race.status == .scheduled else { return .covered }
        if outlook.session?.race.id == race.id { return outlook.stage }
        return race.isOver(at: outlook.now) ? .uncovered : .covered
    }
}

/// One day of the weekend: its date in tall figures, and its sessions beside it.
private struct DayRow<Sessions: View>: View {
    let day: Session?
    let theme: Theme
    @ViewBuilder let sessions: Sessions

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var size = 76

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            theme.text.frame(height: 3)
            if textSize.isAccessibilitySize {
                day?.fullDayText(in: timeZone)
                    .font(.posterTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 12) { sessions }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    date
                    VStack(spacing: 2) { sessions }
                }
            }
        }
    }

    @ViewBuilder private var date: some View {
        if let day {
            let noon = day.time.day(in: timeZone).noon(in: timeZone)
            VStack(alignment: .leading, spacing: 4) {
                Text(noon, format: Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated))
                    .font(.headline)
                    .foregroundStyle(theme.accent)
                Text(noon, format: Date.FormatStyle(timeZone: timeZone).day())
                    .font(.poster(size: size))
                    .fixedSize()
                    // Without the room that the font leaves above and below its figures.
                    .frame(height: size * 0.76)
            }
            .padding(.top, 8)
            .frame(width: size, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(day.fullDayText(in: timeZone))
            .accessibilityAddTraits(.isHeader)
        }
    }
}

private struct SessionRow: View {
    let item: ScheduledSession
    let venue: TimeZone?
    let theme: Theme
    let isMarked: Bool

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isLarge = textSize.isAccessibilitySize
        let side = isLarge ? Alignment.leading : .trailing
        VStack(alignment: .leading, spacing: 2) {
            // Below each other where they do not fit on one line, such as with an old time before the new one.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    name
                    Spacer(minLength: 8)
                    time
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    name
                    time
                        .multilineTextAlignment(isLarge ? .leading : .trailing)
                        .frame(maxWidth: .infinity, alignment: side)
                }
            }
            .font(.title3.bold())
            let layout =
                isLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                stateText
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isMarked ? theme.field : theme.accent)
                VStack(alignment: side.horizontal, spacing: 2) {
                    if let official {
                        // The pencil is beside the time already.
                        Text("Your time")
                        official
                    }
                    if let night { NightLabel(night: night) }
                    if let trackTime { Text(trackTime) }
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: side)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        // At full strength on the accent, where a paler text would be hard to read.
        .opacity(item.state == .over ? Theme.quietOpacity : 1)
        .foregroundStyle(isMarked ? theme.field : theme.text)
        .background { if isMarked { theme.accent } }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [official, night.map { Text($0) }, trackTime.map { Text($0) }].compactMap(\.self)
                .reduce(item.description(in: timeZone)) { Text("\($0), \($1)") })
    }

    private var name: some View { Text(item.session.kind.name) }

    private var time: some View {
        item.timeText(in: timeZone, oldFont: .footnote).monospacedDigit()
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
