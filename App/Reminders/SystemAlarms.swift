import AlarmKit
import ParcFermeKit
import SwiftUI

/// The app's alarms, as iOS holds them. They ring through silent mode and a Focus.
///
/// They have no countdown and no snooze: both would need a Live Activity in the widget extension.
struct SystemAlarms {
    /// An alarm from the debug section, which the plan leaves alone.
    static let debugID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    private var manager: AlarmManager { .shared }

    func permission() -> ReminderPermission {
        switch manager.authorizationState {
        case .notDetermined: .notAsked
        case .denied: .refused
        case .authorized: .allowed
        @unknown default: .refused
        }
    }

    /// Shows iOS's question if it has not been answered yet.
    func askPermission() async {
        // An error is a refusal, which `permission()` tells.
        _ = try? await manager.requestAuthorization()
    }

    /// The ones that have not rung yet.
    func pending() throws -> Set<UUID> {
        do {
            return Set(try manager.alarms.filter { $0.state == .scheduled && $0.id != Self.debugID }.map(\.id))
        } catch  where permission() != .allowed {
            // Without permission there are none.
            return []
        }
    }

    func set(id: UUID, title: String, at date: Date) async throws {
        // A plain string: a localized one can be missing on the alarm after a restart.
        let title = LocalizedStringResource(stringLiteral: title)
        let alert =
            if #available(iOS 26.1, *) {
                AlarmPresentation.Alert(title: title)
            } else {
                AlarmPresentation.Alert(
                    title: title,
                    stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"))
            }
        let attributes = AlarmAttributes<NoMetadata>(
            presentation: AlarmPresentation(alert: alert),
            // An alarm is shown on black.
            tintColor: ThemeStore.shared.theme.tint(for: .dark))
        // A fixed date is the same moment in every time zone.
        _ = try await manager.schedule(id: id, configuration: .alarm(schedule: .fixed(date), attributes: attributes))
    }

    func cancel(_ id: UUID) {
        // It fails if the alarm is gone already.
        try? manager.cancel(id: id)
    }
}

private struct NoMetadata: AlarmMetadata {}
