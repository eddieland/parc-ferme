import SwiftUI

extension Championship {
    /// "Drivers" or "Constructors".
    public var name: LocalizedStringResource {
        switch self {
        case .drivers: "Drivers"
        case .constructors: "Constructors"
        }
    }

    /// Opens the app at this table. As with a race's link, only a widget can use it.
    public var link: URL {
        URL(string: "standings:")!.appending(queryItems: [URLQueryItem(name: "table", value: rawValue)])
    }

    /// The table in such a link, or nil if it is another link.
    public init?(link: URL) {
        guard link.scheme == "standings",
            let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems,
            let table = items.first(where: { $0.name == "table" })?.value
        else { return nil }
        self.init(rawValue: table)
    }
}

extension StandingsOutlook.Label {
    /// "2026 final", or "2027, round 5" while the season is run. "Round 5, Sprint" has no room for the year. Invented
    /// results belong to no season.
    public var text: LocalizedStringResource {
        if isExample { return "Example" }
        if isAfterSprint { return "Round \(round), Sprint" }
        return isFinal ? "\(String(year)) final" : "\(String(year)), round \(round)"
    }
}

extension StandingsOutlook.Row {
    /// The place, or a dash for one that is not in the table.
    public var positionText: Text {
        position.map { Text($0, format: .number) } ?? Text(verbatim: "–")
    }

    /// The points, or a dash as above.
    public var pointsText: Text {
        points.map { Text($0, format: Self.pointsStyle) } ?? Text(verbatim: "–")
    }

    /// "-101", or "0" with as many points as the leader, or nothing for the leader and one that is not in the table.
    public var gapText: Text? {
        guard let gap, position != 1 else { return nil }
        // Not "-0".
        return Text(gap == 0 ? 0 : -gap, format: Self.pointsStyle)
    }

    /// The driver's teams, all of them, because the API does not say which one is the current one.
    public var teamText: String { teams.map(\.shortName).joined(separator: ", ") }

    /// For VoiceOver: "3, George Russell, Mercedes, 294 points, 148 behind the leader".
    public func description(_ championship: Championship) -> Text {
        var name = Text(fullName)
        if championship == .drivers, !teams.isEmpty { name = Text("\(name), \(teamText)") }
        if isFavourite { name = Text("Favourite: \(name)") }
        guard let points else { return Text("\(name), not in this table yet") }
        if let position { name = Text("\(position), \(name)") }
        let text =
            points == 1 ? Text("\(name), 1 point") : Text("\(name), \(points, format: Self.pointsStyle) points")
        guard let gap, position != 1 else { return text }
        return gap == 0
            ? Text("\(text), level with the leader")
            : Text("\(text), \(gap, format: Self.pointsStyle) behind the leader")
    }

    /// Points can be halves.
    fileprivate static var pointsStyle: FloatingPointFormatStyle<Double> { .number.precision(.fractionLength(0...2)) }
}

extension [StandingsOutlook.Row] {
    /// The longest number of each column. All digits are equally wide.
    var widest: (position: Text, points: Text, gap: Text) {
        func longest(_ value: (Element) -> Double?) -> Element? {
            self.max { one, other in
                let lengths = [one, other].map { value($0)?.formatted(Element.pointsStyle).count ?? 0 }
                return lengths[0] < lengths[1]
            }
        }
        return (
            longest { $0.position.map(Double.init) }?.positionText ?? Text(verbatim: ""),
            longest(\.points)?.pointsText ?? Text(verbatim: ""),
            longest { $0.position == 1 ? nil : $0.gap }?.gapText ?? Text(verbatim: "")
        )
    }
}

extension StandingsOutlook.Cover {
    /// What waits: "Monaco GP", "Sprint, Monaco GP", or "3 results, up to Monaco GP".
    public var title: LocalizedStringResource {
        guard let race else { return "The latest results" }
        let name = race.shortName
        if count > 1 {
            return isSprint ? "\(count) results, up to the Sprint, \(name)" : "\(count) results, up to \(name)"
        }
        return isSprint ? "Sprint, \(name)" : "\(name)"
    }

    /// What the button says.
    public var action: LocalizedStringResource {
        count > 1 || race == nil ? "Show the results" : "Show the result"
    }

    /// The same for VoiceOver, where the button can be met without the text above it.
    public var spokenAction: LocalizedStringResource { "\(String(localized: action)): \(String(localized: title))" }

    /// What the standings beside it are. `hasTable` is false if there are none that may show.
    public func explanation(hasTable: Bool) -> LocalizedStringResource {
        if race != nil, !canLift { return "Under the sheet at least until the end of the session." }
        if hasTable { return "Under the sheet. The standings are from before it." }
        return "Under the sheet. There are no earlier standings here."
    }
}

extension StandingsOutlook.Label {
    /// The label with a sign if a newer result is covered.
    func text(with cover: StandingsOutlook.Cover?) -> Text {
        guard cover != nil else { return Text(text) }
        return Text("\(Text(text)) \(Image(systemName: "eye.slash"))")
    }

    /// For VoiceOver: "2027, round 4, without Monaco GP".
    func description(with cover: StandingsOutlook.Cover?) -> Text {
        guard let cover else { return Text(text) }
        return Text("\(Text(text)), without \(Text(cover.title))")
    }
}

extension StandingsOutlook {
    /// Without a table: whether there is one under the cover, or none at all.
    var emptyTitle: LocalizedStringResource { cover == nil ? "Nothing fetched yet" : "Under the sheet" }
    var emptyText: LocalizedStringResource {
        cover == nil ? "Go online and open the app." : "Open the app to show it."
    }
}
