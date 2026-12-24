import ParcFermeKit
import RelevanceKit
import WidgetKit

struct OutlookEntry<Content: Outlook>: TimelineEntry {
    let outlook: Content
    let theme: Theme

    var date: Date { outlook.now }
}

/// The timeline of every widget that shows the calendar.
struct OutlookProvider<Content: Outlook>: TimelineProvider {
    /// The default covers a race weekend from the week before it.
    var limit = 20
    /// What to show from this moment on, for a viewer in this time zone, in at most so many steps.
    let outlooks: @Sendable (Date, TimeZone, Int) -> [Content]

    private func entries(from now: Date, limit: Int) -> [OutlookEntry<Content>] {
        let theme = ThemeStore.shared.theme
        return outlooks(now, .current, limit).map { OutlookEntry(outlook: $0, theme: theme) }
    }

    func placeholder(in _: Context) -> OutlookEntry<Content> { entries(from: .now, limit: 1)[0] }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (OutlookEntry<Content>) -> Void) {
        completion(placeholder(in: context))
    }

    /// Fetches first if it is time to, so that the widget stays right on a phone where the app is never opened.
    func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<OutlookEntry<Content>>) -> Void) {
        Task {
            await SeasonUpdater.refreshCalendar()
            let now = Date.now
            let entries = entries(from: now, limit: limit)
            // Without this the last entry could stay on screen after it stops being right.
            let end = entries.last?.outlook.nextChange ?? .distantFuture
            completion(Timeline(entries: entries, policy: .after(min(end, SeasonStore.shared.nextFetch(after: now)))))
        }
    }

    /// Lets the watch's Smart Stack bring the widget up around a session. The iPhone does not ask for it.
    ///
    /// The system asks from time to time, and at once after `invalidateRelevance(ofKind:)`.
    func relevance() -> WidgetRelevance<Void> {
        let windows = SeasonStore.shared.sessionWindows(from: .now)
        return WidgetRelevance(
            windows.map { window in WidgetRelevanceAttribute(context: .date(interval: window, kind: .scheduled)) })
    }
}

extension SeasonUpdater {
    /// Every widget calls this first, whichever is the first to get a new calendar.
    static func refreshCalendar() async {
        if await widgets.refresh() { WidgetCenter.shared.invalidateRelevance(ofKind: SessionOutlook.widgetKind) }
        // Also without an answer: the app may have been stopped between its own fetch and its plan.
        #if os(iOS)
            await ReminderSync.catchUpInWidget()
        #endif
    }

    /// iOS gives a widget only seconds to make a timeline, so this one waits less long for each answer than the app
    /// does. Most of the time there are none: each kind of data has its own schedule.
    static let widgets = SeasonUpdater(
        store: .shared,
        client: JolpicaClient(userAgent: AppIdentity.current.userAgent, transport: JolpicaClient.network(timeout: 8)))
}
