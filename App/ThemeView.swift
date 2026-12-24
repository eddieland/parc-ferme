import ParcFermeKit
import SwiftUI

/// Chooses the theme, with a preview of the widget and a switch for the app icon.
struct ThemeView: View {
    @Environment(ThemeModel.self) private var themes
    @ScaledMetric(relativeTo: .subheadline) private var columnWidth = 88

    var body: some View {
        @Bindable var themes = themes
        ScrollView {
            VStack(spacing: 24) {
                WidgetPreview(theme: themes.theme)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: columnWidth), alignment: .top)], spacing: 16) {
                    ForEach(Theme.all) { theme in
                        ThemeButton(theme: theme, isSelected: theme == themes.theme) { themes.select(theme) }
                    }
                }

                if themes.canChangeIcon {
                    // A closure, not the method itself: that crashes the compiler in Xcode 26.6.
                    Toggle(isOn: Binding(get: { themes.matchesAppIcon }, set: { themes.setMatchesAppIcon($0) })) {
                        Text("Match the app icon")
                        Text("Otherwise it stays \(Theme.lime.name).")
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
                }
            }
            .padding()
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Theme")
        .navigationBarTitleDisplayMode(.inline)
        .alert("The app icon did not change", isPresented: $themes.iconChangeFailed) {
            // Empty for the system's own OK button.
        } message: {
            Text("Your theme is saved. To try again, turn “Match the app icon” off and on.")
        }
    }
}

private struct ThemeButton: View {
    let theme: Theme
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ThemeCar(theme: theme)
                    .padding(6)
                    .frame(maxWidth: 88, maxHeight: 88)
                    .aspectRatio(1, contentMode: .fit)
                    .background(theme.ground.gradient, in: .rect(cornerRadius: 20))
                    .padding(5)
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 25).strokeBorder(.tint, lineWidth: 3)
                        }
                    }
                Label {
                    Text(theme.title)
                } icon: {
                    if isSelected { Image(systemName: "checkmark") }
                }
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .multilineTextAlignment(.center)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The small widget, about as it looks on the Home Screen.
private struct WidgetPreview: View {
    let theme: Theme

    var body: some View {
        VStack(spacing: 8) {
            NextSessionCard(outlook: SeasonStore.shared.outlook(at: .now), theme: theme)
                .padding(16)
                .frame(width: 170, height: 170)
                .background { ThemeBackground(theme: theme, hasCar: true) }
                .clipShape(.rect(cornerRadius: 26))
                // The card has a fixed size, as a widget does, so its text must not outgrow it.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Text("Widget preview")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { ThemeView() }
        .environment(ThemeModel())
}
