import ParcFermeKit
import SwiftUI
import WidgetKit

@main
struct WatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextSessionWatchWidget()
        DriversWatchWidget()
        ConstructorsWatchWidget()
    }
}

/// The theme's colours where the face shows colours.
@propertyWrapper
struct Colors: DynamicProperty {
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode

    let theme: Theme

    var wrappedValue: ComplicationColors? {
        ComplicationColors(theme: theme, isFullColor: renderingMode == .fullColor, hasBackground: showsBackground)
    }
}
