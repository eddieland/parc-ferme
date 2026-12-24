import SwiftUI
import WidgetKit

/// Whether the widget has the theme's background, and so its colours.
///
/// Not in StandBy, which removes the background, and not on a clear or tinted Home Screen, which makes everything one
/// colour. There the system may still say that it shows the background.
@propertyWrapper
struct HasBackground: DynamicProperty {
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode

    var wrappedValue: Bool { showsBackground && renderingMode == .fullColor }
}
