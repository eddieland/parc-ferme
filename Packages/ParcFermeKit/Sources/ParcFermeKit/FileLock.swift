import Foundation

/// Does this while no other process, and no other task of this one, does something with the same lock file.
///
/// Only for short work: iOS ends an app that is suspended while it holds a lock in the App Group.
func whileLocked<Value>(_ file: URL, _ work: () throws -> Value) throws -> Value {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    // Safe: the call only reads the path, and only while it runs.
    let descriptor = unsafe open(file.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
    guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
    defer { close(descriptor) }  // This also releases the lock.
    guard flock(descriptor, LOCK_EX) == 0 else { throw CocoaError(.fileLocking) }
    return try work()
}
