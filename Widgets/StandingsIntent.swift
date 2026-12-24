import AppIntents
import ParcFermeKit

/// The widget's own settings: which table, and whose row always shows.
struct StandingsIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Standings"
    static let description = IntentDescription("Which standings to show, and a favourite whose row always shows.")

    @Parameter(title: "Show", default: .drivers)
    var table: StandingsTable

    @Parameter(title: "Favourite")
    var driver: DriverChoice?

    @Parameter(title: "Favourite")
    var constructor: ConstructorChoice?

    static var parameterSummary: some ParameterSummary {
        // One favourite at a time: the one that belongs to the table. The type is there for Xcode 26.
        When(\Self.$table, .equalTo, .constructors) {
            Summary {
                \.$table
                \.$constructor
            }
        } otherwise: {
            Summary {
                \.$table
                \.$driver
            }
        }
    }

    var favourite: String? {
        let id =
            switch table {
            case .drivers: driver?.id
            case .constructors: constructor?.id
            }
        return id == StandingsChoice.noFavourite.id ? nil : id
    }
}

enum StandingsTable: String, AppEnum {
    case drivers, constructors

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Standings"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .drivers: "Drivers", .constructors: "Constructors",
    ]

    var championship: Championship {
        switch self {
        case .drivers: .drivers
        case .constructors: .constructors
        }
    }
}

struct DriverChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Driver"
    static let defaultQuery = DriverQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct DriverQuery: EntityQuery {
    func entities(for ids: [String]) -> [DriverChoice] {
        StandingsChoice.find(ids, in: .drivers).map { DriverChoice(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async -> [DriverChoice] {
        await StandingsChoice.all(.drivers).map { DriverChoice(id: $0.id, name: $0.name) }
    }

    func defaultResult() -> DriverChoice? {
        DriverChoice(id: StandingsChoice.noFavourite.id, name: StandingsChoice.noFavourite.name)
    }
}

struct ConstructorChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Constructor"
    static let defaultQuery = ConstructorQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ConstructorQuery: EntityQuery {
    func entities(for ids: [String]) -> [ConstructorChoice] {
        StandingsChoice.find(ids, in: .constructors).map { ConstructorChoice(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async -> [ConstructorChoice] {
        await StandingsChoice.all(.constructors).map { ConstructorChoice(id: $0.id, name: $0.name) }
    }

    func defaultResult() -> ConstructorChoice? {
        ConstructorChoice(id: StandingsChoice.noFavourite.id, name: StandingsChoice.noFavourite.name)
    }
}

extension StandingsChoice {
    /// iOS offers no way to clear a choice, so this is one of them.
    fileprivate static let noFavourite = Self(id: "none", name: String(localized: "None"))

    /// A saved choice that is in no table here, as after the data was removed, keeps its ID for a name. Without an
    /// answer iOS would forget the choice.
    fileprivate static func find(_ ids: [String], in championship: Championship) -> [Self] {
        let known = [noFavourite] + SeasonStore.shared.standingsChoices(championship, at: .now)
        return ids.map { id in known.first { $0.id == id } ?? Self(id: id, name: id) }
    }

    /// Fetches first if nothing is here yet, so that there is something to choose from.
    fileprivate static func all(_ championship: Championship) async -> [Self] {
        var known = SeasonStore.shared.standingsChoices(championship, at: .now)
        if known.isEmpty, await SeasonUpdater.widgets.refresh(.standings) {
            known = SeasonStore.shared.standingsChoices(championship, at: .now)
        }
        return [noFavourite] + known
    }
}
