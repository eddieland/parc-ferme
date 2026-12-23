import SwiftUI

@main
struct ParcFermeApp: App {
    @State private var themes = ThemeModel()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(themes)
        }
    }
}
