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
    /// "2026 final", or "2027, round 5" while the season is run. Invented results belong to no season.
    public var text: LocalizedStringResource {
        if isExample { return "Example" }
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
