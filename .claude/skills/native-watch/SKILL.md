---
name: native-watch
description: >-
  How the Apple Watch app, its complications and its Smart Stack widget in this repository must look, behave and stay up
  to date, from Apple's guidelines for watchOS 27, with a checklist. Use it before you add, change or review anything
  that runs on the watch: a complication, an accessory widget view that the watch shares with the Lock Screen, a watch
  screen, or how the watch gets its data.
---

# Native watch

Read [native-design](../native-design/SKILL.md) too: its rules on live text, times, filled rows and colour hold here,
except where this file says otherwise.
This file has what is different on the watch. [reference.md](reference.md) has the numbers: sizes, type, budgets, and
what is new in watchOS 27.

Rules marked **(ours)** are this project's choice. The others are Apple's, with the source at the end. Build for watchOS
27 only, as for iOS.

## What the watch is for

1. **A glance, not a visit.** Apple's designers plan for about ten seconds of attention. One wrist raise answers one
   question: what is on next, and when?
2. **The complication is the product.** People use complications and notifications more than the app. Design in this
   order: the complication, then the Smart Stack widget, then the app **(ours)**.
3. **Less than the phone, not smaller.** The next session, the weekend and the standings. The season list, the settings
   and the theme picker stay on the iPhone **(ours)**.
4. **It works alone.** The iPhone may be away and the network gone. The calendar bundled in the package means that there
   is always something to show, so never open on a spinner or an empty screen.

## Complications

WidgetKit only: ClockKit is for watchOS 8 and older. All of them are one widget with one purpose, the next session.

| Family | Where | What it shows here (ours) |
| --- | --- | --- |
| `accessoryCorner` | The corners of the face | The short countdown on the outside, the session in the `widgetLabel` |
| `accessoryCircular` | Round slots, and the Smart Stack | The session's short name and the countdown: two lines |
| `accessoryInline` | One line, flat or along the dial | "Race in 26 hours" |
| `accessoryRectangular` | The wide slot, and the Smart Stack | Session and race, the countdown, the start |

1. **Support all four,** as Apple asks where it is possible. Standings are the exception: only the rectangular one has
   room for a table.
2. **Corner.** The face draws what is in `widgetLabel` itself, along the curve, and takes only a `Text`, `Gauge` or
   `ProgressView`. `widgetCurvesContent()` curves the main text too. Leave the label's font and size alone. The hidden
   copy behind a live text (native-design) cannot work in a label: keep the countdown in the main view until you have
   seen it count in a label on a real face.
3. **Circular.** On the top slot of the Infograph face `showsWidgetLabel` is true and there is room for a text along the
   dial: put the race there. Every other face ignores the label, so nothing may be only in it. On the X-Large face the
   system scales the same view up: do not add content for it.
4. **Inline.** The face takes only `Text` and `Image` from it and draws them its own way. It has one tap target. Put the
   words that matter first, because some faces have little room.
5. **Nothing under 12 pt,** after scaling. That is Apple's general minimum on the watch, against 11 pt on the iPhone.
   Leave something out before you shrink. The corner is the exception: Apple's own default there is 10 to 12 pt.
6. **Text styles, not fixed sizes:** Title, Headline, Body and Caption. Larger watches have a larger default, and
   complications get the rounded font by themselves. Fixed sizes stay right for the Lock Screen only.
7. **A line or ring is generally at least 2 pt wide.** A closed ring suits a share of a whole, such as a battery. A
   countdown to a session has no such whole, so it gets no ring, and neither does a session under way: its end is only
   an estimate **(ours)**.
8. **A tap opens the thing it shows:** the next session, or the standings. Not only the app.
9. **Placeholder and gallery preview** show real data from the bundled calendar, with no network and no wait.

## Colour on a face and in the Smart Stack

The same view appears in three ways, and only one of them has a background.

| Where | Background | Text |
| --- | --- | --- |
| A face in full colour | None: the face behind it, often black | `.primary`, with the accent in `theme.tint(for: .dark)` |
| Tinted, on a face or in the Smart Stack | None of ours | White, and what is `widgetAccentable()` in the colour of the face |
| The Smart Stack, in full colour | `containerBackground(for: .widget)` | `theme.text` and `theme.accent` |

1. **On a face, colour is never the only sign** of something. Many people tint every complication.
   `theme.tint(for: .dark)` on a full-colour face is an exception to native-design, which keeps theme colours off the
   Lock Screen **(ours)**. A tint replaces it.
2. **`widgetAccentable()` shows more here.** On the iPhone both groups are white. On most faces the accented one takes
   the face's colour. X-Large does the opposite, and some faces colour both. So mark one thing, the countdown, and let
   it read well either way.
3. **Pictures lose their colours** on a tinted face: watchOS ignores `.fullColor`. So no car, flag or team colour is
   needed to understand a complication.
4. **In the Smart Stack, use the theme's field.** Apple asks for a background that people recognise, and black is only
   the default. The field and the text change together: Tangerine, Blueberry and Workshop have light fields, and white
   text cannot be read on them. No pattern under it, because text covers all of it **(ours)**.
5. **Glass is the system's.** Do not draw it. Standard controls have the watchOS 27 look already.

## The Smart Stack

1. **Say when it matters,** with `relevance()` of the timeline provider and `RelevantContext.date(interval:kind:)`.
   `TimelineEntry.relevance`, with its score, does nothing on the watch.
2. **Be sparing.** From an hour before a session until its usual end, not the whole weekend **(ours)**. Something that
   is always relevant never is. `.scheduled` ranks higher than `.default`, and `.informational` lower.
3. **Start with a timeline.** That is Apple's advice for an app that is also on iOS, and people can pin or add that
   kind. Apple also suggests a second widget with a `RelevanceConfiguration`, which appears only when it is relevant and
   can show several things at once. Not for now **(ours)**. If it comes, `associatedKind(_:)` prevents doubles.
4. **Three lines of text** is Apple's own layout for a widget made of words. No more than that.

## Staying up to date

1. **The countdown costs nothing.** The system counts. A timeline entry is only for a real change, as in
   `SessionOutlook.nextChange`, and entries are at least about 5 minutes apart.
2. **The watch fetches for itself,** with `SeasonUpdater` and its own App Group folder, within the limits in `PLAN.md`.
   Apple calls WatchConnectivity an extra, never the only way, because the iPhone can be away.
3. **The iPhone sends what only it knows:** the theme and the planned alarms. The favourite is a setting of each
   standings widget, not of the app, so the watch's widget has its own.
   - `updateApplicationContext` for the state. The newest replaces what is waiting, and it works while the watch is out
     of reach.
   - `transferCurrentComplicationUserInfo` for what a complication must show soon, such as a moved start. Only if
     `isComplicationEnabled`, and 50 times a day: after that it is sent as a plain `transferUserInfo`.
     **New in watchOS 27: it works with WidgetKit.** Older articles say that it does not.
4. **The watch sends back** only an answer about an alarm. Only the iPhone plans them: see `PLAN.md`.
5. **On the watch,** `.backgroundTask(.watchConnectivity)` receives it, saves it in the App Group and then calls
   `WidgetCenter.shared.reloadTimelines(ofKind:)`. Finish every task: one left open uses up the time, and the app is
   then ended.
6. **Show what you have, and say how old it is** if that matters. Never hide old data behind a placeholder.
7. **No push.** It needs a server, and this app has none.

## The app

1. **Open on the answer.** The first screen is the next session, with no list to choose from.
2. **Pages that the Digital Crown turns:** a `TabView` with `.tabViewStyle(.verticalPage)`. First the next session, then
   the weekend, then the standings **(ours)**. A page is one screen high. One that scrolls comes last.
3. **At most one level deeper (ours).** Apple says as shallow as possible. A large title only on a root screen, and none
   where there is a back button.
4. **The Crown and touch both work** for everything. System lists, tabs and scroll views do that by themselves. Scroll
   down, not sideways.
5. **Double tap** already turns pages and scrolls. Do not set a `.primaryAction` on a page that does either.
6. **Targets** are 44 pt high, and 28 pt at the very least. A button is as wide as the screen, and at most two with text
   stand side by side. Corner buttons go in the toolbar.
7. **Black behind, colour with a meaning.** watchOS has no light mode. Use `containerBackground(_:for: .tabView)`, never
   a filled rectangle, and never one of the light fields. No bright colour over the whole screen where it stays on.
8. **Margins:** `scenePadding`, not numbers. Leave the safe area only when you must, as for a background. On a larger
   watch, make things larger and do not add more.
9. **Text** grows up to the third accessibility size. A page may then scroll.
10. **Few rows:** what matters now, such as the first drivers, then the rest.

## Always On

Every watch that runs watchOS 27 has it, also the SE 3. The wrist goes down, and the app or the face stays on, dimmed.
This holds for complications too: they get the same `isLuminanceReduced`.

1. **The layout stays the same.** What remains does not move. Seconds, pictures and large fills may go.
2. **Dim what is not the answer** with `isLuminanceReduced`: large fills become dark or an outline, and the countdown
   stays bright.
3. **Seconds may stop.** The app then gets about one update a minute, so the countdown has to be right without them.
   Use `Text` that the system keeps up to date, or `TimelineView(.everyMinute)` or `.explicit` with the time from its
   context, never `.now`: the system asks for views up to 5 minutes ahead.
4. **Nothing here is private,** so nothing is hidden.

## Alarms and notifications

The watch already mirrors the iPhone's alarms and notifications. The watch app sends none of its own, or both would
come. `PLAN.md` says who plans them. A mirrored notification must make sense from its title alone, because the first
look is brief.

## In this repository

**There is no watch app yet.** It is PR 7 in `PLAN.md`. The accessory views in the package were made for the Lock
Screen, and these parts are not ready for the watch:

- `NextSessionCircular` has two lines of 11 pt that may shrink to 60%. Three lines of 12, 16 and 12 pt are about 47 pt
  high, and the circle of a 40 mm watch is 42 pt: use two lines there.
- `NextSessionRectangular` and `StandingsRectangular` have fixed sizes, and texts that may shrink below 12 pt. They also
  use the default text colour, which is white on the watch: on a light field in the Smart Stack it cannot be read.
- `NextSessionView` in `Widgets` gives every family a `ThemeBackground` with its pattern. The Lock Screen drops it, but
  the Smart Stack would draw it.
- There is no corner view, no `widgetLabel` and no `relevance()`.
- `HasBackground`, `OutlookProvider`, `SeasonUpdater.widgets`, `StandingsProvider`, `StandingsEntry` and
  `StandingsIntent` are in the `Widgets` target. A second widget extension needs them too: share them, do not
  copy them. `HasBackground` tells the first two rows of the colour table from the third, and should need no change.
- "Go online and open the app." has to be true on the watch as well.

**Setting it up:**

- `systemSmall` and the other system families do not exist on watchOS, so `supportedFamilies` needs `#if os(watchOS)`.
- `accessoryCorner` exists only on watchOS, and `widgetLabel` and `widgetCurvesContent` not on macOS. In the package
  they also need `#if os(watchOS)`, or `make test-kit` breaks. So the tests on the Mac cannot draw the corner.
- `AppIdentity` stops the app at launch if `AppGroupID` is not in the Info.plist. Both new targets need it, and the App
  Group entitlement.
- `StandingsProvider` needs `recommendations()` that returns `[]`. That makes the widget configurable on the watch.
- The IDs must start with the iPhone app's: `$(APP_BUNDLE_ID).watchkitapp`, as Apple does, and one more part for its
  widgets. They belong in `Config/App.xcconfig`, and `WKCompanionAppBundleIdentifier` reads the app's from there. Set
  `WKRunsIndependentlyOfCompanionApp`, because the watch fetches for itself.
- Keep the kinds `NextSession` and `Standings`, and never change them: faces are matched by them too.
- **The icon is cut to a circle.** The car and the painted name of the iPhone's icon fit in it only just, off the
  middle. Apple wants the subject in the middle, no unneeded words, and no black background. Ask the owner about the car
  alone, made by `design/recolor.py`.

**Out of scope,** as in `PLAN.md`: Live Activities. Controls are no use either: there is nothing here to switch.

## Checklist

Extend the tests that draw and measure the cards to the watch's views first: contrast on every theme's field, and no
text under 12 pt but in the corner. A picture drawn on a Mac or for an iPhone has that system's text sizes, so the
layout needs a watch simulator. Look at the **smallest (40 mm)** and the **largest (49 mm)**:

- [ ] At arm's length, for one second: is the countdown what you read?
- [ ] Each family on a real face: a corner, the top of Infograph, a plain round slot, one line, and the wide one.
- [ ] The longest texts: "Sprint Qualifying", "26 hours, 12 minutes", "Not confirmed", and a time in the 12-hour format.
- [ ] The other states: no start time, under way, season over, and nothing fetched yet.
- [ ] Full colour and a tinted face. In the Smart Stack: Lime, and a light field such as Workshop.
- [ ] Always On, with the button in the simulator's bar. Does anything move? Is the countdown still right?
- [ ] The app with the Crown alone, then with touch alone, then at the largest text size.
- [ ] A tap on each complication opens what it shows, also when the app was closed.
- [ ] VoiceOver says each complication as one sentence.
- [ ] Airplane Mode on the first launch: is there still an answer?

**Only a real watch can show:** `transferCurrentComplicationUserInfo`, which the simulator does not support, how often
the system reloads a complication, and what the Smart Stack suggests. Say so in the pull request, and ask the owner.
WidgetKit Developer Mode, in Settings → Developer, lifts the limits while you test.

## Sources

Read on 2026-12-24, when watchOS 27.3 was current. How to read them again is in
[reference.md](reference.md#reading-apple-again).

- [Designing for watchOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-watchos),
  [Complications](https://developer.apple.com/design/human-interface-guidelines/complications),
  [Widgets](https://developer.apple.com/design/human-interface-guidelines/widgets),
  [Always On](https://developer.apple.com/design/human-interface-guidelines/always-on),
  [Digital Crown](https://developer.apple.com/design/human-interface-guidelines/digital-crown),
  [watch sizes](https://developer.apple.com/documentation/watchos-apps/supporting-multiple-watch-sizes)
- [An effective interface since watchOS 10](https://developer.apple.com/documentation/watchos-apps/creating-an-intuitive-and-effective-ui-in-watchos-10),
  which watchOS 27 still follows
- [`widgetLabel`](https://developer.apple.com/documentation/swiftui/view/widgetlabel(label:)),
  [accented rendering](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass),
  [widget backgrounds](https://developer.apple.com/documentation/widgetkit/displaying-the-right-widget-background)
- [Relevance in the Smart Stack](https://developer.apple.com/documentation/widgetkit/widget-suggestions-in-smart-stacks)
- [Keeping a widget up to date](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date),
  [keeping a watch app up to date](https://developer.apple.com/documentation/watchos-apps/keeping-your-watchos-app-s-content-up-to-date),
  [WatchConnectivity](https://developer.apple.com/documentation/watchconnectivity/transferring-data-with-watch-connectivity)
- [Always On in an app](https://developer.apple.com/documentation/watchos-apps/designing-your-app-for-the-always-on-state),
  [timelines in an app](https://developer.apple.com/documentation/watchos-apps/updating-watchos-apps-with-timelines)
- Sessions: [watchOS Group Lab, WWDC26](https://developer.apple.com/videos/play/wwdc2026/8014/),
  [WidgetKit foundations, WWDC26](https://developer.apple.com/videos/play/wwdc2026/277/),
  [What's new in watchOS 26](https://developer.apple.com/videos/play/wwdc2025/334/),
  [Design widgets for the Smart Stack](https://developer.apple.com/videos/play/wwdc2023/10309/),
  [Design and build apps for watchOS 10](https://developer.apple.com/videos/play/wwdc2023/10138/),
  [Go further with complications](https://developer.apple.com/videos/play/wwdc2022/10051/)
