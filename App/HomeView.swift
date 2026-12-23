import ParcFermeKit
import SwiftUI

struct HomeView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No calendar yet",
                systemImage: "calendar",
                description: Text("The season calendar will appear here.")
            )
            .navigationTitle(AppIdentity.current.displayName)
            .safeAreaInset(edge: .bottom) {
                Text("Unofficial. Not associated with Formula 1.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
    }
}

#Preview {
    HomeView()
}
