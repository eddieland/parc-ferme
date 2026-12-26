import ParcFermeKit
import SwiftUI

/// The big race that comes before the next Grand Prix, on the home screen.
struct BigRaceRow: View {
    let outlook: BigRaceOutlook

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        PosterDayRow(day: outlook.race.start.day(in: timeZone).noon(in: timeZone), country: outlook.race.country) {
            outlook.headline
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.tint)
            Text(outlook.race.name)
                .font(.posterTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("\(outlook.race.name), \(outlook.race.country)")
            (textSize.isAccessibilitySize ? fullWhen : outlook.whenBesideDate)
                .font(.subheadline)
                .quiet()
                .accessibilityLabel(fullWhen)
        }
        .accessibilityElement(children: .combine)
    }

    private var fullWhen: Text { outlook.race.isMissingTime ? Text("\(outlook.when), TBC") : outlook.when }
}

/// A race of a series that somebody follows, in the week of a Grand Prix. It has no countdown and no accent: the week
/// belongs to the Grand Prix.
struct SharedRaceRow: View {
    let outlook: BigRaceOutlook

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(outlook.race.name)
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("\(outlook.race.name), \(outlook.race.country)")
                outlook.alsoWhen
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
            .quiet()
            .frame(maxWidth: .infinity, alignment: .leading)
            CountryFlag(outlook.race.country, height: 24)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One big race: when it is, where, and the organiser's page that says so.
struct BigRaceView: View {
    let race: BigRace
    let timeZone: TimeZone
    /// The series whose season it links to, if any.
    let linkedSeries: BigRace.Series?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var textSize
    /// The home screen's clock is not enough: that one follows what comes first there, and not each race.
    @State private var now = Date.now
    @Environment(ReminderModel.self) private var reminders
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    /// Its time was taken back after somebody asked for a reminder. They can still change their mind.
    private var isWaitingForTime: Bool {
        !race.isCancelled && race.start.start == nil && reminders.settings.reminder(for: race) != .off
    }

    var body: some View {
        let outlook = BigRaceOutlook(race: race, now: now, timeZone: timeZone)
        let theme = themes.theme.onScreen(in: colorScheme)
        List {
            Group {
                BigRaceHeader(race: race, headline: headline(outlook), theme: theme)
                    .listRowSeparator(.hidden, edges: .top)
                facts
                if race.isAhead(at: now) || isWaitingForTime { ReminderSection(race: race) }
                if !outlook.isOver, !race.isCancelled, BigRaceStore.shared.races.contains(race) {
                    RaceKeyTimesSection(race: race, now: now, timeZone: timeZone)
                }
                PosterHeading(text: "From the organiser")
                ForEach(race.sources, id: \.self) { page in
                    Link(page.host() ?? page.absoluteString, destination: page)
                        .fontWeight(.semibold)
                        // One theme's accent is its text's colour.
                        .underline()
                        .foregroundStyle(.tint)
                }
                PosterNote {
                    Text(
                        """
                        Read on \(race.read.noon(in: .current), format: .dateTime.day().month().year()). The date can \
                        change after that. Unofficial, and not associated with the organiser.
                        """)
                }
                .listRowSeparator(.hidden, edges: .bottom)
            }
            .posterRow(theme)
        }
        .posterTitle(race.name)
        .posterScreen()
        .task(id: Moment(phase: scenePhase, timeZone: timeZone, start: race.start)) {
            guard scenePhase == .active else { return }
            now = .now
            while let change = nextChange {
                guard (try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow))) != nil else { return }
                now = max(change, .now)
            }
        }
    }

    private var nextChange: Date? {
        let outlook = BigRaceOutlook(race: race, now: now, timeZone: timeZone)
        let keyTimes = RaceKeyTime.allCases.compactMap { race.keyTimeDate(for: $0) }.filter { $0 > now }
        return ([outlook.nextChange].compactMap(\.self) + keyTimes).min()
    }
}

extension BigRaceView {
    /// Nothing counts down to a cancelled race.
    fileprivate func headline(_ outlook: BigRaceOutlook) -> Text? {
        if race.isCancelled { return Text("Cancelled") }
        return outlook.isOver ? nil : outlook.headline
    }

    @ViewBuilder fileprivate var facts: some View {
        Group {
            LabeledContent("Date") { race.dateText(in: timeZone) }
            if let start = race.startTimeText(in: timeZone) {
                LabeledContent("Start") {
                    VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                        start
                        if let there = race.trackTimeText(in: timeZone) {
                            Text(there).font(.footnote)
                        }
                    }
                    // Or VoiceOver reads the label again before the second time.
                    .accessibilityElement(children: .combine)
                }
            }
            if let length = race.lengthText { LabeledContent("Length") { Text(length) } }
            if let linkedSeries {
                NavigationLink(value: HomeView.Screen.series(linkedSeries)) {
                    LabeledContent("Season") { Text(linkedSeries.title) }
                }
            }
        }
        .labeledContentStyle(.poster)
        if race.isMissingTime {
            PosterNote { Text("This app has no confirmed start time.") }
        }
    }
}

/// Where the race is, and how long it is until then.
private struct BigRaceHeader: View {
    let race: BigRace
    /// Nil if the race is over.
    let headline: Text?
    let theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headline?
                .font(.title3.bold())
                .monospacedDigit()
                .foregroundStyle(theme.accent)
            PosterName(race.locality)
            HStack {
                Text(race.country)
                    .font(.title3.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                CountryFlag(race.country, height: 44)
            }
        }
        .padding(.bottom, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct Moment: Equatable {
    let phase: ScenePhase
    let timeZone: TimeZone
    let start: SessionTime
}

/// Asks for a notification or an alarm before this race.
private struct ReminderSection: View {
    let race: BigRace

    @Environment(ReminderModel.self) private var reminders

    var body: some View {
        PosterHeading(text: "Remind me")
        if BigRaceStore.shared.races.contains(race) {
            // All three at once: a screen of its own for three words would only be one more step.
            Picker("Remind me", selection: reminder) {
                bigRaceReminderOptions()
            }
            .pickerStyle(.inline)
            .labelsHidden()
            if reminder.wrappedValue == .notification { NotificationPermissionRow() }
            if reminder.wrappedValue == .alarm,
                reminders.alarmPermission != .allowed || reminders.plan?.isUnset(race) == true
            {
                AlarmPermissionRow()
            }
        } else if BigRaceStore.shared.isOn {
            // A widget from before the change can still lead here.
            Text("You do not follow this series in Settings, so no reminder can come.")
        } else {
            Text("Great races of other series are off in Settings, so no reminder can come.")
        }
        if let note { PosterNote { Text(note) } }
    }

    /// What is planned, and not what was just chosen: iOS may still be asking for permission.
    private var note: LocalizedStringKey? {
        guard let start = race.start.start else {
            let isOff = reminders.settings.reminder(for: race) == .off
            return isOff ? nil : "It can only come once the start time is known."
        }
        if let time = reminders.plan?.alarmDate(for: race)?.ringText(before: start, in: reminders.timeZone) {
            return "Rings at \(time), through silent mode and a Focus."
        }
        if let time = reminders.plan?.notificationDate(for: race)?.ringText(before: start, in: reminders.timeZone) {
            return "Comes at \(time)."
        }
        if reminders.plan?.isWaiting(race) == true {
            return
                "iOS has no room for more notifications now. Open the app in the four weeks before the race to get it."
        }
        return nil
    }

    private var reminder: Binding<BigRaceReminder?> {
        Binding {
            reminders.settings.reminderChoice(for: race)
        } set: { reminder in
            if let reminder { reminders.setReminder(reminder, for: race) }
        }
    }
}

/// Every race of the list that is not over, also in the week of a Grand Prix if somebody follows its series.
struct BigRaceList: View {
    let now: Date

    @Environment(\.timeZone) private var timeZone
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = themes.theme.onScreen(in: colorScheme)
        let races = BigRaceStore.shared.listed.filter { !$0.isOver(at: now) }
        let isFollowing = races.contains(where: \.isForFollowersOnly)
        List {
            Group {
                ForEach(races) { race in
                    NavigationLink(value: HomeView.Screen.bigRace(race.id)) { BigRaceListRow(race: race) }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .listRowSeparator(race.id == races.first?.id ? .hidden : .automatic, edges: .top)
                }
                if !races.isEmpty {
                    PosterNote {
                        Text(
                            isFollowing
                                ? "In the week of a Grand Prix, the widgets and the watch show only the Grand Prix."
                                : "In the week of a Grand Prix, only the Grand Prix shows.")
                    }
                    .listRowSeparator(.hidden, edges: .bottom)
                }
            }
            .posterRow(theme)
        }
        .overlay {
            if races.isEmpty { ContentUnavailableView("No more races in this list", systemImage: "calendar") }
        }
        .posterTitle(
            isFollowing
                ? String(localized: "Great races of other series") : String(localized: "Weeks without a Grand Prix")
        )
        .posterScreen()
    }
}

private struct BigRaceListRow: View {
    let race: BigRace

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        PosterDayRow(
            day: race.start.day(in: timeZone).noon(in: timeZone), country: race.isCancelled ? nil : race.country
        ) {
            Text(race.name)
                .strikethrough(race.isCancelled)
                .font(.posterTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("\(race.name), \(race.country)")
            (textSize.isAccessibilitySize ? fullWhen : race.whenBesideDate(in: timeZone))
                .font(.subheadline)
                .quiet()
                .accessibilityLabel(fullWhen)
        }
        .accessibilityElement(children: .combine)
    }

    private var fullWhen: Text {
        let date = race.dateText(in: timeZone)
        if race.isCancelled { return Text("\(date) · Cancelled") }
        let time = race.startTimeText(in: timeZone) ?? (race.isMissingTime ? Text("TBC") : nil)
        return time.map { Text("\(date), \($0)") } ?? date
    }
}
