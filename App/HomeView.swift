import ParcFermeKit
import SwiftUI

struct HomeView: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No calendar yet",
                systemImage: "calendar",
                description: Text("The season calendar will appear here.")
            )
            .navigationTitle(AppIdentity.current.displayName)
            .toolbar {
                NavigationLink {
                    ThemeView()
                } label: {
                    Label("Theme", systemImage: "paintpalette")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("Unofficial. Not associated with Formula 1.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
        .tint(themes.theme.tint(for: colorScheme))
    }
}

#Preview {
    HomeView()
        .environment(ThemeModel())
}
