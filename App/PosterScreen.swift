import ParcFermeKit
import SwiftUI

extension View {
    /// Puts a screen on the theme's field, with the bar and the system's own parts in colours that fit it.
    func posterScreen() -> some View { modifier(PosterScreen()) }

    /// The screen's title, which gets smaller where the bar has no room for it, instead of being cut.
    func posterTitle(_ title: String) -> some View {
        navigationTitle(title).toolbar {
            ToolbarItem(placement: .principal) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    /// A row of a poster's list: on the field, between the same margins as the poster. The one row that stands out is
    /// filled with the accent instead. Its text must not be quiet.
    func posterRow(_ theme: Theme, isFilled: Bool = false) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(isFilled ? theme.field : theme.text)
            .listRowBackground(isFilled ? theme.accent : theme.field)
            .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
            .listRowSeparatorTint(theme.text.opacity(0.3))
            .listSectionSeparator(.hidden, edges: .top)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            .alignmentGuide(.listRowSeparatorTrailing) { $0.width }
    }

    /// Text that steps back, as pale as every theme can still be read.
    func quiet() -> some View { opacity(Theme.quietOpacity) }
}

private struct PosterScreen: ViewModifier {
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let theme = themes.theme.onScreen(in: colorScheme)
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            // Rows fade out under the bar. A hard edge is a brighter band across the field.
            .scrollEdgeEffectStyle(.soft, for: .top)
            .background(theme.field)
            .foregroundStyle(theme.text)
            .tint(theme.accent)
            .environment(\.colorScheme, theme.colorScheme)
            .toolbarColorScheme(theme.colorScheme, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// A heading between the rows of a poster.
struct PosterHeading: View {
    let text: Text

    init(text: Text) {
        self.text = text
    }

    init(text: LocalizedStringKey) {
        self.text = Text(text)
    }

    var body: some View {
        text
            .font(.posterTitle)
            .padding(.top, 14)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A day in tall figures, and beside it what is on that day.
struct PosterDayRow<Content: View>: View {
    /// Nil if it is not known.
    let day: Date?
    var country: String?
    @ViewBuilder let content: Content

    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var size = 64

    var body: some View {
        HStack(spacing: 14) {
            // Very large text needs the width. Beside it, the content then has to say the date.
            if !textSize.isAccessibilitySize {
                Group {
                    if let day {
                        Text(day, format: Date.FormatStyle(timeZone: timeZone).day())
                    } else {
                        Text(verbatim: "?")
                    }
                }
                .font(.poster(size: size))
                .fixedSize()
                // Without the room that the font leaves above and below its figures.
                .frame(width: size, height: size * 0.8, alignment: .leading)
                // The content says the whole date.
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
            if let country { CountryFlag(country, height: 34) }
        }
    }
}

/// A button of a poster: filled with the accent, or only its outline for the lesser one of two.
struct PosterButtonStyle: ButtonStyle {
    let isFilled: Bool

    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let theme = themes.theme.onScreen(in: colorScheme)
        // Round ends for one line. A capsule would cut the corners of two, which very large text needs.
        let shape = RoundedRectangle(cornerRadius: 22)
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(isFilled ? theme.field : theme.accent)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background {
                if isFilled {
                    shape.fill(theme.accent)
                } else {
                    shape.strokeBorder(theme.accent, lineWidth: 2)
                }
            }
            .contentShape(shape)
            .opacity(configuration.isPressed || !isEnabled ? 0.6 : 1)
    }
}

extension ButtonStyle where Self == PosterButtonStyle {
    static var poster: Self { Self(isFilled: true) }
    static var posterOutline: Self { Self(isFilled: false) }
}

/// Smaller text that explains the rows above it.
struct PosterNote<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.footnote)
            .quiet()
    }
}

/// A fact on a poster: what it is on the left, and its value on the right, or below in very large text.
struct PosterFactStyle: LabeledContentStyle {
    @Environment(\.dynamicTypeSize) private var textSize

    func makeBody(configuration: Configuration) -> some View {
        let isLarge = textSize.isAccessibilitySize
        let layout =
            isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            configuration.label
                .quiet()
            configuration.content
                .multilineTextAlignment(isLarge ? .leading : .trailing)
                // In a list, an inner stack cuts long text at the largest size.
                .fixedSize(horizontal: false, vertical: true)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity, alignment: isLarge ? .leading : .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

extension LabeledContentStyle where Self == PosterFactStyle {
    static var poster: Self { Self() }
}
