import SwiftUI
import WidgetKit

/// A small bar in the colour of a driver's team, or in two colours for two teams.
///
/// It only repeats what the text says. The outline is in the colour of the text, so the bar can be seen on every
/// background, also where a team's colour is close to it. Clear and tinted Home Screens and the Lock Screen have one
/// colour for everything, so there it is left out.
public struct TeamMark: View {
    let teams: [Team]

    @Environment(\.widgetRenderingMode) private var renderingMode
    /// As high as the capitals beside it, about.
    @ScaledMetric(relativeTo: .body) private var height = 14.0

    public init(teams: [Team]) {
        self.teams = teams
    }

    public var body: some View {
        if renderingMode == .fullColor {
            VStack(spacing: 0) {
                ForEach(teams.suffix(2), id: \.id) { team in
                    Rectangle().fill(team.color ?? .clear)
                }
            }
            .frame(width: height * 0.36, height: height)
            .clipShape(.rect(cornerRadius: 1.5))
            .overlay { RoundedRectangle(cornerRadius: 1.5).strokeBorder(.foreground, lineWidth: 0.75) }
            // An empty outline would look like a white team.
            .opacity(teams.contains { $0.color != nil } ? 1 : 0)
            // Level with the middle of the capitals beside it.
            .alignmentGuide(.firstTextBaseline) { [height] in $0[VerticalAlignment.center] + height * 0.4 }
            .accessibilityHidden(true)
        }
    }
}
