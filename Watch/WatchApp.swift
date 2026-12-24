import ParcFermeKit
import SwiftUI
import WidgetKit

@main
struct WatchApp: App {
    @State private var phone = PhoneLink()

    var body: some Scene {
        WindowGroup {
            NavigationStack { NextSessionScreen(theme: phone.theme) }
        }
        // The iPhone's choices also arrive while the app is closed.
        .backgroundTask(.watchConnectivity) { await phone.receivePending() }
    }
}
