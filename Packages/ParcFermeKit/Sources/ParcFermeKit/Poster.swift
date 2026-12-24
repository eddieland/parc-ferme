import SwiftUI

/// The top of the app's home screen: the days to the next race, the car, and where and when it is.
public struct SeasonPoster: View {
    let theme: Theme
    let season: Season
    let now: Date

    @Environment(\.timeZone) private var timeZone

    public init(theme: Theme, season: Season, now: Date) {
        self.theme = theme
        self.season = season
        self.now = now
    }

    public var body: some View {
        TimelineView(.explicit(Self.changes(in: season, from: now, in: timeZone))) { timeline in
            // Whichever is later: `now` is newer when the app comes back to the front.
            let date = max(now, timeline.date)
            let outlook = Self.outlook(of: season, at: date, in: timeZone)
            PosterCard(
                theme: theme, stage: outlook.stage, count: Self.count(to: outlook.session, at: date, in: timeZone),
                race: outlook.session?.race, underWay: Self.underWay(outlook))
        }
    }

    /// By the widgets' rules, so that both show the same race and the same sheet.
    nonisolated static func outlook(
        of season: Season, at now: Date, in timeZone: TimeZone = .current
    ) -> SessionOutlook {
        KnownSeasons(seasons: [season]).outlook(at: now, in: timeZone)
    }

    /// The session that is on, as in the widgets.
    nonisolated static func underWay(_ outlook: SessionOutlook) -> String? {
        outlook.isUnderWay ? String(localized: "\(String(localized: outlook.title)) under way") : nil
    }

    /// The largest text: when the race is, in calendar days where the viewer is.
    nonisolated static func count(
        to next: NextSession?, at now: Date, in timeZone: TimeZone = .current
    ) -> PosterCount {
        if next?.race.status == .notConfirmed { return .notConfirmed }
        guard let raceDay = next?.race.raceTime?.day(in: timeZone) else { return .noRace }
        let days = raceDay.days(since: Day(now, in: timeZone))
        return days > 0 ? .days(days) : .raceDay
    }

    /// Now, then each local midnight, each start or usual end of a session, and the end of the news about a start that
    /// has moved, until the season is over.
    ///
    /// Not isolated, because SwiftUI does not promise to read a schedule on the main actor.
    nonisolated static func changes(
        in season: Season, from now: Date, in timeZone: TimeZone = .current
    ) -> UnfoldFirstSequence<Date> {
        sequence(first: now) { date in
            let outlook = outlook(of: season, at: date, in: timeZone)
            return outlook.session.map { session in
                min(session.until, Day(date, in: timeZone).end(in: timeZone), outlook.nextChange ?? .distantFuture)
            }
        }
    }
}

/// What the poster counts.
enum PosterCount: Equatable {
    /// Whole days on the calendar, at least one.
    case days(Int)
    case raceDay, notConfirmed, noRace

    /// The words in place of a number.
    var words: LocalizedStringResource {
        switch self {
        case .days(1): "1 day"
        case .days(let days): "\(days) days"
        case .raceDay: "Race day"
        case .notConfirmed: "Maybe"
        case .noRace: "See you"
        }
    }

    /// For VoiceOver.
    var spoken: LocalizedStringResource {
        switch self {
        case .days(1): "Next race tomorrow"
        case .days(let days): "Next race in \(days) days"
        case .raceDay: "Race day"
        case .notConfirmed: "Next race not confirmed"
        case .noRace: "See you next season"
        }
    }
}

/// What a theme's poster says.
struct PosterWords {
    let line: String
    /// Repeated at the foot of the poster, faintly.
    var backdrop: String?

    /// By theme ID, one for every theme.
    static let all = [
        "lime": Self(line: "Lights out soon"),
        "ice": Self(line: "It’s hammer time", backdrop: "TICK TOCK"),
        "redHot": Self(line: "Box, box. No, stay out!", backdrop: "PLAN A PLAN B PLAN C PLAN D"),
        "charge": Self(line: "Tu tu du du", backdrop: "SIMPLY LOVELY"),
        "tangerine": Self(line: "Papaya rules", backdrop: "AFTER YOU NO, AFTER YOU"),
        "runway": Self(line: "Does it come in pink?", backdrop: "FRONT ROW"),
        "blueberry": Self(line: "Ask my big brother", backdrop: "PLOP"),
        "workshop": Self(line: "Held together by hope", backdrop: "CLANK BANG CLONK"),
        "disco": Self(line: "Vorsprung durch Disco", backdrop: "UNTZ"),
        "riptide": Self(line: "Smooth operator", backdrop: "SPLASH"),
        "loaded": Self(line: "Money’s no object", backdrop: "💰"),
        "blackTie": Self(line: "Fashionably late", backdrop: "SORRY WE’RE LATE"),
    ]
}

extension Theme {
    /// The theme's own line, above the poster.
    public var line: String { PosterWords.all[id]?.line ?? name }

    /// The theme for a whole screen. In dark mode a light field and its dark text change places, so that no screen is
    /// bright at night. The other themes have a dark field already.
    public func onScreen(in colorScheme: ColorScheme) -> Theme {
        guard isLight, colorScheme == .dark else { return self }
        return Theme(
            id: id, name: name, emoji: emoji, car: car, ground: ground, field: text, text: .white, accent: darkTint,
            pattern: pattern, patternColor: patternColor, lightTint: lightTint, darkTint: darkTint)
    }

    /// For text and controls of the system on this field.
    public var colorScheme: ColorScheme { isLight ? .light : .dark }
}

extension Font {
    /// The poster's letters: heavy and narrow, so that they can be tall.
    public static func poster(size: Double) -> Font { .system(size: size, weight: .black).width(.compressed) }

    /// The same as a heading, in a size that follows the viewer's text size.
    public static let posterTitle = Font.largeTitle.weight(.heavy).width(.compressed)
}

struct PosterCard: View {
    let theme: Theme
    let stage: CoverStage
    let count: PosterCount
    var race: Race?
    var underWay: String?
    /// Zero in the test that looks at what is behind the text.
    var textOpacity = 1.0
    /// Zero in the test that looks at how much of a number the car covers.
    var carOpacity = 1.0

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            if count == .noRace {
                Text("next season")
                    .font(.poster(size: 56))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(theme.accent)
                    .opacity(textOpacity)
                    .padding(.bottom, 10)
            }
            if let race {
                PosterTown(race.locality)
                    .opacity(textOpacity)
                HStack {
                    Text(race.name)
                        .font(.title3.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(textOpacity)
                    Spacer(minLength: 0)
                    CountryFlag(race.country, height: 38)
                }
                .padding(.bottom, 12)
                theme.text.frame(height: 3)
                when(race)
                    .font(.title3.bold())
                    .foregroundStyle(theme.accent)
                    .opacity(textOpacity)
                    .padding(.vertical, 12)
            }
        }
        .foregroundStyle(theme.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder private var top: some View {
        if textSize.isAccessibilitySize {
            // The text below needs the room more than the car.
            words(size: 120)
        } else if case .days(let days) = count, days < 100 {
            // Two digits are smaller, to leave room for the car. On a narrow iPhone it may touch a digit.
            let isWide = days > 9
            HStack(alignment: .top, spacing: isWide ? 8 : 12) {
                number(days, size: isWide ? 216 : 330)
                unit(days)
            }
            .frame(maxWidth: .infinity, minHeight: isWide ? 250 : 262, alignment: .topLeading)
            .overlay {
                GeometryReader { area in
                    PosterCar(theme: theme, stage: stage)
                        .frame(width: min(isWide ? 212 : 224, area.size.width * (isWide ? 0.58 : 0.61)))
                        .opacity(carOpacity)
                        .padding(.trailing, -10)
                        .padding(.bottom, 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if case .days(let days) = count {
                    HStack(alignment: .top, spacing: 8) {
                        number(days, size: 200)
                        unit(days)
                    }
                } else {
                    words(size: 150)
                }
                PosterCar(theme: theme, stage: stage)
                    .frame(width: count == .raceDay ? 296 : 236)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, -6)
            }
            .padding(.bottom, 8)
        }
    }

    /// As high as its digits, without the room that a font leaves above and below them.
    private func number(_ days: Int, size: Double) -> some View {
        Text(days, format: .number)
            .font(.poster(size: size))
            .tracking(-size / 50)
            .fixedSize()
            .opacity(textOpacity)
            .frame(height: size * 0.74)
    }

    private func unit(_ days: Int) -> some View {
        Text(days == 1 ? "day" : "days")
            .font(.poster(size: 56))
            .fixedSize()
            .foregroundStyle(theme.accent)
            .opacity(textOpacity)
            .frame(height: 52)
    }

    private func words(size: Double) -> some View {
        Text(count.words)
            .font(.poster(size: size))
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .opacity(textOpacity)
            .frame(height: size * 0.82)
    }

    /// The session that is on, or else the day and the time of the race.
    @ViewBuilder
    private func when(_ race: Race) -> some View {
        if let underWay {
            Text(underWay)
        } else if let session = race.sessions.last(where: { $0.kind == .race }) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    session.fullDayText(in: timeZone)
                    Spacer(minLength: 12)
                    time(of: session, in: race)
                }
                .lineLimit(1)
                VStack(alignment: .leading) {
                    session.fullDayText(in: timeZone)
                    time(of: session, in: race)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func time(of session: Session, in race: Race) -> Text {
        race.status == .notConfirmed ? Text("Not confirmed") : session.timeText(in: timeZone)
    }

    /// The count comes first, also while a session is on.
    var spoken: Text {
        let words = Text(count.spoken)
        guard let race else { return words }
        let name = Text("\(words), \(race.spokenName(withPlace: true))")
        if let underWay { return Text("\(name), \(underWay)") }
        guard race.status == .scheduled, let session = race.sessions.last(where: { $0.kind == .race }) else {
            return name
        }
        let time = session.time.start == nil ? Text("time to be confirmed") : session.spokenTimeText(in: timeZone)
        return Text("\(name), \(session.fullDayText(in: timeZone)), \(time)")
    }
}

/// The town of a race, as large as the width allows.
public struct PosterTown: View {
    let name: String

    public init(_ name: String) {
        self.name = name
    }

    public var body: some View {
        Text(name)
            .font(.poster(size: 104))
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            // Without the room that the font leaves above its letters, but with that for the tail of a "g".
            .frame(height: 94)
            .padding(.bottom, 8)
    }
}

/// The car in front of a disc in the colour of the theme's ground, with the theme's pattern printed on it. No text
/// lies on either.
public struct PosterCar: View {
    let theme: Theme
    let stage: CoverStage

    public init(theme: Theme, stage: CoverStage) {
        self.theme = theme
        self.stage = stage
    }

    public var body: some View {
        ThemeCar(theme: theme, stage: stage)
            .background { PosterDisc(theme: theme).padding(-8) }
            .accessibilityHidden(true)
    }
}

private struct PosterDisc: View {
    let theme: Theme

    var body: some View {
        Canvas { context, size in
            // The pattern called sun is a disc itself.
            guard let pattern = theme.pattern, pattern != .sun else { return }
            // The right part of the pattern has the most of it.
            let scale = size.height / ThemePattern.size.height
            context.translateBy(x: size.width - ThemePattern.size.width * scale, y: 0)
            context.scaleBy(x: scale, y: scale)
            context.opacity = max(pattern.opacity, 0.3)
            context.fill(pattern.path, with: .color(theme.discPattern))
        }
        .background(theme.ground)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.circle)
    }
}

extension Theme {
    /// The pattern's colour on the ground. Where they are nearly the same, it is the car's.
    fileprivate var discPattern: Color {
        let (one, other) = (patternColor.resolve(in: .init()), ground.resolve(in: .init()))
        let distance = abs(one.red - other.red) + abs(one.green - other.green) + abs(one.blue - other.blue)
        return distance < 0.4 ? car : patternColor
    }
}

/// The foot of the poster: the theme's words, over and over. Nothing for a theme without any.
public struct PosterFoot: View {
    let theme: Theme

    @Environment(\.dynamicTypeSize) private var textSize

    public init(theme: Theme) {
        self.theme = theme
    }

    public var body: some View {
        if let backdrop = PosterWords.all[theme.id]?.backdrop, !textSize.isAccessibilitySize {
            PosterBackdrop(text: backdrop, color: theme.accent, opacity: theme.emoji == nil ? 0.14 : 0.3)
                .frame(height: 150)
                .mask { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .center) }
        }
    }
}

/// Rows of the same words, tilted, over the whole strip.
private struct PosterBackdrop: View {
    let text: String
    let color: Color
    let opacity: Double

    var body: some View {
        Canvas { context, size in
            let words = context.resolve(
                Text(text).font(.system(size: 38, weight: .black)).foregroundStyle(color))
            let step = words.measure(in: CGSize(width: 2000, height: 100)).width + 14
            let reach = hypot(size.width, size.height) / 2
            context.opacity = opacity
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.rotate(by: .degrees(-6))
            for row in -Int(reach / 50)...Int(reach / 50) {
                // Each row starts elsewhere, so that the words do not line up.
                let shift = (Double(row) * 0.4).truncatingRemainder(dividingBy: 1) * step
                for x in stride(from: shift - reach - step, to: reach, by: step) {
                    context.draw(words, at: CGPoint(x: x, y: Double(row) * 50), anchor: .leading)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
