import ParcFermeKit
import SwiftUI

/// Chooses how long before the start something comes, on a screen of its own: a menu cuts its text off at the largest
/// sizes. It is not the system's own screen for that, which mixes the poster's colours with its background.
struct LeadPicker: View {
    let title: LocalizedStringResource
    @Binding var lead: Int

    var body: some View {
        NavigationLink {
            LeadList(title: title, lead: $lead)
        } label: {
            LabeledContent {
                LeadText(lead: lead)
            } label: {
                Text(title)
            }
        }
    }
}

private struct LeadList: View {
    let title: LocalizedStringResource
    @Binding var lead: Int

    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            // Also goes back if the person taps the one that is chosen already.
            Picker(selection: Binding(get: { lead }, set: { choose($0) })) {
                ForEach(ReminderSettings.leads.reversed(), id: \.self) { LeadText(lead: $0) }
            } label: {
                Text(title)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .posterRow(themes.theme.onScreen(in: colorScheme))
        }
        .posterTitle(String(localized: title))
        .posterScreen()
    }

    private func choose(_ choice: Int) {
        lead = choice
        dismiss()
    }
}

private struct LeadText: View {
    let lead: Int

    var body: some View {
        switch lead {
        case 0: Text("At the start")
        case 60: Text("1 hour before")
        default: Text("\(lead) minutes before")
        }
    }
}
