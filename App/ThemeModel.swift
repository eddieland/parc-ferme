import ParcFermeKit
import UIKit
import WidgetKit

/// The chosen theme, for the app's views. Saves each change and passes it on to the widgets and the app icon.
@Observable @MainActor
final class ThemeModel {
    private(set) var theme: Theme
    private(set) var matchesAppIcon: Bool
    var iconChangeFailed = false

    /// Read when used: it is false until the app has launched, and this model may be made before that.
    var canChangeIcon: Bool { UIApplication.shared.supportsAlternateIcons }
    private let store: ThemeStore
    private var isChangingIcon = false

    init(store: ThemeStore = .shared) {
        self.store = store
        theme = store.theme
        matchesAppIcon = store.matchesAppIcon
    }

    func select(_ theme: Theme) {
        guard theme != self.theme else { return }
        self.theme = theme
        store.theme = theme
        WidgetCenter.shared.reloadAllTimelines()
        Task { await WatchLink.shared.send() }
        updateIcon()
    }

    func setMatchesAppIcon(_ matches: Bool) {
        matchesAppIcon = matches
        store.matchesAppIcon = matches
        updateIcon()
    }

    private var wantedIcon: String? { matchesAppIcon ? theme.alternateIconName : nil }

    /// Changes the icon only if it is not the wanted one already, because iOS shows an alert each time.
    private func updateIcon() {
        guard canChangeIcon, !isChangingIcon else { return }
        isChangingIcon = true
        Task {
            defer { isChangingIcon = false }
            var icon: String?
            repeat {  // Again if another theme was chosen meanwhile.
                icon = wantedIcon
                guard UIApplication.shared.alternateIconName != icon else { continue }
                do {
                    try await UIApplication.shared.setAlternateIconName(icon)
                } catch {
                    iconChangeFailed = true
                    return
                }
            } while icon != wantedIcon
        }
    }
}
