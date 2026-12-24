import ParcFermeKit
import SwiftUI
import WidgetKit

/// The next session. The app is here to carry the complications, and to fetch and show the same data.
struct NextSessionScreen: View {
    let theme: Theme

    @Environment(\.scenePhase) private var scenePhase
    @State private var outlook = SeasonStore.shared.outlook(at: .now)

    var body: some View {
        NextSessionComplication(
            outlook: outlook, shape: .rectangular,
            colors: ComplicationColors(theme: theme, isFullColor: true, hasBackground: true)
        )
        .frame(height: 82)
        .padding(.horizontal)
        .containerBackground(theme.field, for: .navigation)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            outlook = SeasonStore.shared.outlook(at: .now)
            if await SeasonUpdater.live.refresh() {
                outlook = SeasonStore.shared.outlook(at: .now)
                WidgetCenter.shared.reloadAllTimelines()
            }
            if await SeasonUpdater.live.refresh(.standings) { WidgetCenter.shared.reloadAllTimelines() }
        }
        .task(id: outlook) {
            guard let change = outlook.nextChange,
                (try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow))) != nil
            else { return }
            outlook = SeasonStore.shared.outlook(at: max(change, .now))
        }
    }
}

extension SeasonUpdater {
    static let live = SeasonUpdater(
        store: .shared, client: JolpicaClient(userAgent: AppIdentity.current.userAgent))
}
