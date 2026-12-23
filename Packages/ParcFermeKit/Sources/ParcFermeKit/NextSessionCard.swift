import SwiftUI

/// What the small next-session widget shows, without its background. The app previews the widget with it.
public struct NextSessionCard: View {
    let theme: Theme
    let hasBackground: Bool

    /// - Parameters:
    ///   - theme: the theme to show.
    ///   - hasBackground: false where the system removes the background, and the theme's text colours with it.
    public init(theme: Theme, hasBackground: Bool = true) {
        self.theme = theme
        self.hasBackground = hasBackground
    }

    public var body: some View {
        // Large text needs the room more than the car does.
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 0) {
                text.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                ThemeCar(theme: theme)
                    .frame(minHeight: 60, idealHeight: 60, maxHeight: .infinity)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            text
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Next session")
                .font(.headline)
                .foregroundStyle(hasBackground ? theme.text : .primary)
            Text("No calendar yet")
                .font(.subheadline)
                .foregroundStyle(hasBackground ? theme.accent : .primary)
        }
        .accessibilityElement(children: .combine)
    }
}
