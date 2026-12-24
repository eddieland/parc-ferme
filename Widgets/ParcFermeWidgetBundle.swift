import SwiftUI
import WidgetKit

@main
struct ParcFermeWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextSessionWidget()
        WeekendWidget()
        CalendarWidget()
    }
}
