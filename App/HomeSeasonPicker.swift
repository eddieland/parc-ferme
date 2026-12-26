import ParcFermeKit
import SwiftUI

/// The same field and accent as the standings switch, with room to stack the labels at large sizes.
struct HomeSeasonPicker: View {
    let selection: HomeSeason
    let theme: Theme
    let select: (HomeSeason) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { buttons(onOneLine: true) }
            VStack(spacing: 0) { buttons(onOneLine: false) }
        }
        .clipShape(.rect(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22).strokeBorder(theme.accent, lineWidth: 2)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Season")
        .textCase(nil)
    }

    @ViewBuilder private func buttons(onOneLine: Bool) -> some View {
        button(.formula1, title: Text("Formula 1"), spoken: Text("Formula 1"), onOneLine: onOneLine)
        button(.wec, title: Text("WEC"), spoken: Text("World Endurance Championship"), onOneLine: onOneLine)
    }

    private func button(_ season: HomeSeason, title: Text, spoken: Text, onOneLine: Bool) -> some View {
        let isSelected = selection == season
        return Button {
            select(season)
        } label: {
            title
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: onOneLine, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isSelected ? theme.field : theme.text)
                .background(isSelected ? theme.accent : theme.field)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A race or the end of a season that Home can scroll back to.
enum HomeSeasonAnchor: Hashable {
    case poster, picker
    case formulaRace(Race.ID)
    case wecRace(BigRace.ID)
    case formulaFooter, wecFooter

    static var listSpace: NamedCoordinateSpace { .named("Home season list") }
}

extension View {
    /// A List can scroll to a row by ID. Record which rows intersect its viewport while a switch is available.
    func homeSeasonAnchor(_ id: HomeSeasonAnchor, report: ((HomeSeasonAnchor, Bool) -> Void)?) -> some View {
        Group {
            if let report {
                onGeometryChange(for: Bool.self) { proxy in
                    let space = HomeSeasonAnchor.listSpace
                    guard let viewport = proxy.bounds(of: space) else { return false }
                    let row = proxy.frame(in: space)
                    return row.maxY > 0 && row.minY < viewport.height
                } action: { isVisible in
                    report(id, isVisible)
                }
                .onDisappear { report(id, false) }
            } else {
                self
            }
        }
        .id(id)
    }
}
