import Foundation

/// Keeps the reminder settings and record on disk, where the app and its widgets can read them.
public struct ReminderStore: Sendable {
    private let folder: URL

    /// The store in the App Group, or in the bundle's own container in a build without that entitlement.
    public static let shared = Self(
        folder: (AppIdentity.current.sharedContainerURL?.appending(path: "Library/Application Support")
            ?? .applicationSupportDirectory).appending(path: "Reminders"))

    public init(folder: URL) {
        self.folder = folder
    }

    /// The saved settings, or the defaults if none were saved.
    ///
    /// It throws if there is a file that cannot be read, as before the first unlock after a restart. That must not
    /// pass for the defaults: everything that is pending would be taken away.
    public func settings() throws -> ReminderSettings { try read("settings") ?? ReminderSettings() }

    public func save(_ settings: ReminderSettings) throws { try write(settings, "settings") }

    /// The saved record. A damaged one, or one from another version of the app, counts as empty: the next run compares
    /// with what iOS holds and writes a new one.
    func record() throws -> ReminderRecord {
        do {
            return try read("record") ?? ReminderRecord()
        } catch is DecodingError {
            return ReminderRecord()
        }
    }

    func save(_ record: ReminderRecord) throws { try write(record, "record") }

    func url(_ name: String) -> URL { folder.appending(path: "\(name).json") }

    func read<Value: Decodable>(_ name: String) throws -> Value? {
        do {
            return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url(name)))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    func remove(_ name: String) throws { try FileManager.default.removeItem(at: url(name)) }

    func write(_ value: some Encodable, _ name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url(name), options: .atomic)
    }
}
