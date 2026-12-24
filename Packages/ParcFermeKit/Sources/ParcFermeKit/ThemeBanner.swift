import SwiftUI

/// The theme's line, the session that is on or else when the next race is, and the car: the top of the app's home
/// screen.
public struct ThemeBanner: View {
    let theme: Theme
    let season: Season
    let now: Date

    public init(theme: Theme, season: Season, now: Date) {
        self.theme = theme
        self.season = season
        self.now = now
    }

    public var body: some View {
        TimelineView(.explicit(Self.changes(in: season, from: now))) { timeline in
            // Whichever is later: `now` is newer when the app comes back to the front.
            let date = max(now, timeline.date)
            let outlook = Self.outlook(of: season, at: date)
            BannerCard(theme: theme, stage: outlook.stage, detail: Self.detail(of: outlook, at: date))
        }
    }

    /// By the widgets' rules, so that both show the same race and the same sheet.
    nonisolated static func outlook(
        of season: Season, at now: Date, in timeZone: TimeZone = .current
    ) -> SessionOutlook {
        KnownSeasons(seasons: [season]).outlook(at: now, in: timeZone)
    }

    /// The session that is on, as in the widgets, or else when the race is.
    nonisolated static func detail(
        of outlook: SessionOutlook, at now: Date, in timeZone: TimeZone = .current
    ) -> String {
        if outlook.isUnderWay { return String(localized: "\(String(localized: outlook.title)) under way") }
        return countdown(to: outlook.session, at: now, in: timeZone)
    }

    /// When the race is, in calendar days where the viewer is.
    nonisolated static func countdown(to next: NextSession?, at now: Date, in timeZone: TimeZone = .current) -> String {
        if next?.race.status == .notConfirmed { return "Next race not confirmed" }
        guard let raceDay = next?.race.raceTime?.day(in: timeZone) else { return "See you next season" }
        switch raceDay.days(since: Day(now, in: timeZone)) {
        case ...0: return "Race day"
        case 1: return "Next race tomorrow"
        case let days: return "Next race in \(days) days"
        }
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

/// What a theme's banner says.
struct BannerWords {
    let line: String
    /// Repeated behind the line, faintly.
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

struct BannerCard: View {
    let theme: Theme
    let stage: CoverStage
    let detail: String
    /// Zero in the test that looks at what is behind the text.
    var textOpacity = 1.0

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .title) private var lineSize = Self.lineSize
    @ScaledMetric(relativeTo: .title) private var textWidth = Self.textWidth

    static let lineSize = 25.0
    /// Room for the longest word of any line at that size.
    static let textWidth = 155.0

    private var words: BannerWords? { BannerWords.all[theme.id] }

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(words?.line ?? theme.name)
                    .font(.system(size: lineSize, weight: .heavy))
                    .foregroundStyle(theme.text)
                    .opacity(textOpacity)
                    // Above the patch that clears the backdrop behind the small line.
                    .zIndex(1)
                Text(detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .opacity(textOpacity)
                    .background {
                        // Clears the backdrop here: some accents are only just readable on the plain field.
                        RoundedRectangle(cornerRadius: 14).fill(theme.field).padding(-14).blur(radius: 4)
                    }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: textSize.isAccessibilitySize ? nil : textWidth, maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                ThemeCar(theme: theme, stage: stage)
                    // Smaller where the text needs the room, or its longest words would break.
                    .frame(maxWidth: 150)
                    .layoutPriority(1)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.vertical, 16)
        .frame(minHeight: 150)
        .background {
            if let backdrop = words?.backdrop, !textSize.isAccessibilitySize {
                BannerBackdrop(text: backdrop, color: theme.accent, opacity: theme.emoji == nil ? 0.14 : 0.3)
            }
        }
        .background(theme.field)
        .clipShape(.rect(cornerRadius: 26))
        .accessibilityElement(children: .combine)
    }
}

/// Rows of the same words, tilted, over the whole card.
private struct BannerBackdrop: View {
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
