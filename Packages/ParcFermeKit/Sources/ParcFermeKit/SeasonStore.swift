import Foundation

/// The calendar in the app, from official pages.
public struct PublishedCalendar: Decodable, Sendable {
    let year: Int
    let published: Day
    let races: [Race]

    public static let bundled: [Self] = {
        guard let url = Bundle.module.url(forResource: "season-2027", withExtension: "json") else {
            fatalError("The bundled calendar is missing")
        }
        do {
            return [try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))]
        } catch {
            fatalError("The bundled calendar cannot be read: \(error)")
        }
    }()
}

/// The season on this device: what the API said last, or else the calendar in the app.
///
/// It only reads files, so a widget can use it at any time. `SeasonUpdater` does the fetching.
public struct SeasonStore: Sendable {
    private let folder: URL
    private let published: [PublishedCalendar]

    public init(folder: URL, published: [PublishedCalendar] = PublishedCalendar.bundled) {
        self.folder = folder
        self.published = published
    }

    /// The store in the App Group, or in the bundle's own container in a build without that entitlement.
    public static let shared = Self(
        folder: (AppIdentity.current.sharedContainerURL?.appending(path: "Library/Application Support")
            ?? .applicationSupportDirectory).appending(path: "Season"))

    /// The next session and when it starts, or nil when the season is over and the next one is not known yet.
    ///
    /// It never uses the network. For a widget's timeline, ask again with the time each session starts.
    public func nextSession(after now: Date) -> NextSession? {
        season(at: now)?.nextSession(after: now)
    }

    /// The season to show: the one being run, or the next one as soon as it is known.
    public func season(at now: Date) -> Season? {
        let year = Day(now, in: .gmt).year
        return seasonWithSessionsLeft(at: now)
            ?? [year + 1, year, year - 1].lazy.compactMap(season(year:)).first
            ?? published.last.flatMap { season(year: $0.year) }
    }

    /// The same, but it throws if there is a file that cannot be read, as before the first unlock after a restart.
    ///
    /// `season(at:)` gives the calendar in the app then. That will do on a screen, but notifications would go back to
    /// its times.
    public func readableSeason(at now: Date) throws -> Season? {
        let year = Day(now, in: .gmt).year
        for year in year - 1...year + 1 {
            do {
                _ = try Data(contentsOf: url("season-\(year)"))
            } catch CocoaError.fileReadNoSuchFile {
                continue
            }
        }
        return season(at: now)
    }

    /// The season to ask the API for.
    func yearToFetch(at now: Date) -> Int {
        let year = Day(now, in: .gmt).year
        return seasonWithSessionsLeft(at: now)?.year ?? (season(year: year) == nil ? year : year + 1)
    }

    private func seasonWithSessionsLeft(at now: Date) -> Season? {
        let year = Day(now, in: .gmt).year
        return [year, year + 1].lazy.compactMap(season(year:)).first { $0.nextSession(after: now) != nil }
    }

    func season(year: Int) -> Season? {
        let calendar = published.last { $0.year == year }
        if let record = record(year: year) { return record.season(published: calendar?.races ?? []) }
        return calendar.map { Season(year: year, races: $0.races, source: .bundled($0.published)) }
    }

    // MARK: Files

    /// Nil if there is no file, or it is damaged or from another version of the app: the next fetch replaces it.
    func record(year: Int) -> SeasonRecord? {
        guard let record: SeasonRecord = read("season-\(year)"), record.version == SeasonRecord.currentVersion,
            record.year == year, !record.races.isEmpty
        else { return nil }
        return record
    }

    func save(_ record: SeasonRecord) throws { try write(record, "season-\(record.year)") }

    /// When the API was last asked, and how long to leave it alone after that.
    struct Attempt: Codable, Equatable {
        let date: Date
        var wait: TimeInterval

        /// A date well in the future means that the device's clock was wrong then or is wrong now, so it does not
        /// count.
        func allowsAnother(at now: Date) -> Bool {
            date.timeIntervalSince(now) > 3600 || now.timeIntervalSince(date) >= wait
        }
    }

    var lastAttempt: Attempt? { read("last-attempt") }

    func save(_ attempt: Attempt) throws { try write(attempt, "last-attempt") }

    private func url(_ name: String) -> URL { folder.appending(path: "\(name).json") }

    private func read<Value: Decodable>(_ name: String) -> Value? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write(_ value: some Encodable, _ name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url(name), options: .atomic)
    }
}
