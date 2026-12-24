# Watch reference

The numbers behind [SKILL.md](SKILL.md). All are Apple's, in points, read on 2026-12-24.

## New in watchOS 27

Little changed for this app. Apple's watchOS engineers said at WWDC26 that there is no major new guidance for widgets,
and that the design from watchOS 10 with the glass from 26 carries over by itself.

| What | Means here |
| --- | --- |
| [`transferCurrentComplicationUserInfo` works with WidgetKit](https://developer.apple.com/documentation/watchos-release-notes/watchos-27-release-notes) | The iPhone can wake the watch to update a complication |
| Glass has darker edges, and content parts more clearly when it scrolls | Standard controls have it. Check any of our own fills against it |
| Built with the 27 SDK, `TabView.selection` changes only past the middle between two pages | Do not start work that must come early from the selection |
| `WKExtension` and `WKExtensionDelegate` are deprecated | Use the SwiftUI `App` and `.backgroundTask` |
| Reordering, Foundation Models over the network, heart rate zones | Not needed |

The notes for 27.2, 27.3 and the 27.4 beta have nothing on widgets, complications or WatchConnectivity.

Since watchOS 26, and still right: `RelevanceConfiguration`, controls, updates by push, and widgets that people
configure on the watch.

## Watches and widget sizes

[watchOS 27 runs on](https://support.apple.com/en-us/108926) SE 3, Series 9 and later, and Ultra 2 and later. So these
are all the sizes, and Series 6 to 8, SE 2 and the first Ultra are out. All of them have Always On: Apple's article for
developers still says that the SE does not, but
[the SE 3 does](https://www.apple.com/newsroom/2025/09/apple-introduces-apple-watch-se-3/).

| Watch | Widget in the Smart Stack |
| --- | --- |
| 40 mm: SE 3 | 152 × 69.5 |
| 41 mm: Series 9 | 165 × 72.5 |
| 42 mm: Series 10 and later | 176 × 72.5 |
| 44 mm: SE 3 | 173 × 76.5 |
| 45 mm: Series 9 | 184 × 80.5 |
| 46 mm: Series 10 and later | 194 × 80.5 |
| 49 mm: Ultra 2 | 191 × 81.5 |
| 49 mm: Ultra 3 and 4 | 198 × 81.5 |

From the
[widget specifications](https://developer.apple.com/design/human-interface-guidelines/widgets#watchOS-dimensions),
updated on 2026-10-13. The 42 mm is wider but lower than the 44 mm, so neither is simply "the larger one".

## Complication sizes

From the [complications page](https://developer.apple.com/design/human-interface-guidelines/complications), which is
older: its last change to the sizes was in 2022. It has nothing for 42 and 46 mm of today, and the "42 mm" in some of
its tables is the old Series 3. Use these to plan, let SwiftUI lay out, and look at the real thing.

| | 40 mm | 41 mm | 44 mm | 45 and 49 mm |
| --- | --- | --- | --- | --- |
| Circular, whole | 42 | 44.5 | 47 | 50 |
| Circular, inside a closed ring | 27 | 28.5 | 31 | 32 |
| Corner, large round content | 32 | 34 | 36 | 38 |
| Corner, beside a label or gauge | 20 | 21 | 22 | 24 |
| Rectangular, whole | 162 × 69 | 171.5 × 73 | 184 × 78 | 193 × 82 |
| Rectangular, under a title | 150 × 47 | 159 × 50 | 171 × 54 | 178.5 × 56 |
| Default text, circular | 12 | 12.5 | 13 | 14.5 |
| Default text, rectangular | 16.5 | 17.5 | 18 | 19.5 |
| Default text, corner | 10 | 10.5 | 11 | 12 |

## Type

16 pt is the default on the watch and 12 pt the minimum, from
[Typography](https://developer.apple.com/design/human-interface-guidelines/typography). The default text size depends on
the watch. Size and line height:

| Style | 40 to 42 mm | 44 to 49 mm | Largest, AX3 |
| --- | --- | --- | --- |
| Large Title | 36 / 38.5 | 40 / 42.5 | 46 / 48.5 |
| Title 1 | 34 / 36.5 | 38 / 40.5 | 44 / 47 |
| Title 2 | 28 / 30.5 | 30 / 32.5 | 36 / 38.5 |
| Title 3 | 19 / 21.5 | 20 / 22.5 | 26 / 28.5 |
| Headline, Body | 16 / 18.5 | 17 / 19.5 | 23 / 25.5 |
| Caption 1 | 15 / 17.5 | 16 / 18.5 | 20 / 22.5 |
| Caption 2 | 14 / 16.5 | 15 / 17.5 | 19 / 21.5 |
| Footnote 1 | 13 / 15.5 | 14 / 16.5 | 18 / 20.5 |
| Footnote 2 | 12 / 14.5 | 13 / 15.5 | 17 / 19.5 |

Apple's table does not name the 46 mm. The page promises larger text sizes in widgets only for iOS, iPadOS and visionOS,
so do not count on them in a complication.

The system font is SF Compact, and SF Compact Rounded in complications. No light weights.

## Budgets

| What | How much |
| --- | --- |
| Reloads of a widget that is looked at often | 40 to 70 a day, so one in 15 to 60 minutes. Each widget has its own |
| On the active face | The best served. Apple's engineers expect one in 15 to 20 minutes |
| In the Smart Stack only | By how often it is looked at: perhaps once a day |
| Between two timeline entries | At least about 5 minutes |
| `transferCurrentComplicationUserInfo` | 50 a day, only for a complication on the active face |
| Background refresh of the app | About 4 an hour, with a complication on the active face. One is planned at a time |
| One background task | A few seconds |

Reloads that do not count: the app is in front, or a tap in the widget ran an intent. Low battery stops background tasks
whatever the budget. So nothing may depend on a reload that comes on time, and the timeline must be right without one.

`isComplicationEnabled` is false if the widget is only in the Smart Stack. Then use `updateApplicationContext`, or
`transferUserInfo` if every message must arrive. Neither is as fast as the complication's.

## Code to start from

A corner, whose label the face draws. `shortCountdown` and `sessionName` stand for texts that the package has inside
`SessionOutlook`, so the view belongs in the package:

```swift
#if os(watchOS)
    shortCountdown
        .widgetCurvesContent()
        .widgetAccentable()
        .widgetLabel { sessionName }
#endif
```

When the widget matters, in a `TimelineProvider`. The soonest goes first, because the system may use only some of them.
`RelevantContext` is from RelevanceKit, so the file probably needs that import:

```swift
import RelevanceKit

func relevance() async -> WidgetRelevance<Void> {
    WidgetRelevance(
        intervals.map { WidgetRelevanceAttribute(context: .date(interval: $0, kind: .scheduled)) })
}
```

What arrives from the iPhone, in the watch's `App`. Read the data in the delegate of `WCSession`, and return only when
it is saved:

```swift
.backgroundTask(.watchConnectivity) { await inbox.finishReceiving() }
```

These follow Apple's documentation and have not been compiled here. Correct them if the SDK disagrees.

## Reading Apple again

The guidelines and the documentation are empty pages without JavaScript, but each has a plain version: add `.md` to its
address.

```sh
curl -fsS https://developer.apple.com/design/human-interface-guidelines/widgets.md
curl -fsS https://developer.apple.com/documentation/watchos-release-notes.md   # links to every version's notes
```

A session's page, `developer.apple.com/videos/play/wwdc2026/8014/`, has the transcript in its HTML. The change log at
the end of a guideline says when it last changed. When a new watchOS is out, read its release notes for WidgetKit,
SwiftUI, Smart Stack, Complications and Watch Connectivity, then change these two files and their dates.
