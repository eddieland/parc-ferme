---
name: native-watch
description: >-
  How the Apple Watch app, its complications and its Smart Stack widget in this repository must look, behave and stay up
  to date, from Apple's guidelines for watchOS 27, with a checklist. Use it before you add, change or review anything
  that runs on the watch: a complication, an accessory widget view that the watch shares with the Lock Screen, a watch
  screen, or how the watch gets its data.
---

# Native watch

Read [native-design](../native-design/SKILL.md) too: its rules on live text, times and colour hold here, except where
this file says otherwise. [reference.md](reference.md) has the numbers: sizes, type, budgets, and what is new in watchOS
27.

Rules marked **(ours)** are this project's choice. The others are Apple's, with the source at the end. Build for watchOS
27 only, as for iOS.

## What the watch is for

1. **A glance, not a visit.** Apple's designers plan for about ten seconds of attention. One wrist raise answers one
   question: what is on next, and when?
2. **The complication is the product.** People use complications and notifications more than the app. Design in this
   order: the complication, then the Smart Stack widget, then the app **(ours)**.
3. **Less than the phone, not smaller.** The next session, the weekend and the standings. The season list and all
   settings stay on the iPhone **(ours, asked for)**.
4. **It works alone.** The iPhone may be away and the network gone. The calendar bundled in the package means that there
   is always something to show, so never open on a spinner or an empty screen.

## Complications

WidgetKit only: ClockKit is for watchOS 8 and older. The next session has all four shapes. Each championship has a
widget of its own, in the wide shape.

| Shape | Where | What it shows here |
| --- | --- | --- |
| Circular | Round slots, and the Smart Stack | The session's short name, and a countdown in one unit |
| Corner | The corners of the face | The short name along the corner, the countdown in the label on the curve inside it |
| Inline | One line, flat or along the dial | The short name and the countdown |
| Rectangular | The wide slot, and the Smart Stack | Session and race, the countdown, the start |

1. **Every shape has its own view,** in `Complications.swift`. Only the wide one is shared with the Lock Screen. Round
   is 42 points on the smallest watch against 72 there. Wide is 150 by 57. Only that has
   room for a table.
2. **Live text and curves,** as tried. A face bends the corner's label, and the inline shape too on many faces. There,
   `Text(.currentDate, format:)` is not drawn, and it can take the whole label with it, without a warning. Use
   `curvedHeadline`: a `Text(timerInterval:)`, and for days a plain text with a timeline entry at each midnight. Live
   text does not bend as the corner's main content either, so the session's name goes there.
3. **Corner.** The label takes only a `Text`, `Gauge` or `ProgressView`. Leave its font and size to the face.
4. **Circular.** On the top slot of the Infograph face `showsWidgetLabel` is true, and there is room for a text along
   the dial. Every other face ignores that label, so nothing may be only in it. On the X-Large face the system scales
   the same view up: do not add content for it.
5. **Inline.** The face takes only `Text` and `Image` from it and draws them its own way. It has one tap target. Put the
   words that matter first, because some faces have little room.
6. **Aim for 12 pt or more,** after shrinking. That is Apple's general minimum on the watch, against 11 pt on the
   iPhone. Leave something out before you shrink: "AMR" for "Aston Martin", or a race without its "GP". In
   the app, large text wraps instead: it cannot shrink enough, and a time that ends in "…" is lost. The tests measure
   the round and the wide shape and the app's pages at the usual text size, to within a point. The corner is the
   exception: Apple's own default there is 10 to 12 pt.
7. **Sizes grow with the watch.** Apple prefers text styles. The wide and the round complication have fixed sizes that
   grow with the shape, because the shape is all that they can fill **(ours)**. The corner has one size everywhere. The
   app's screens use text styles.
8. **A line or ring is generally at least 2 pt wide.** A closed ring suits a share of a whole, such as a battery. A
   countdown to a session has no such whole, so it gets no ring, and neither does a session under way: its end is only
   an estimate **(ours)**.
9. **A tap opens the thing it shows:** the next session, or that table. Not only the app.
10. **Placeholder and gallery preview** show real data, with no network and no wait: for the next session, from the
    bundled calendar. The standings have none before the first fetch, so the gallery then shows invented names
    (`isPreview: true`), and no other place does.

## Colour on a face and in the Smart Stack

The same view appears in three ways, and only one of them has a background.

| Where | Background | Text |
| --- | --- | --- |
| A face in full colour | None: the face behind it, often black | `.primary`, with the accent in `theme.tint(for: .dark)` |
| Tinted, on a face or in the Smart Stack | None of ours | White, and what is `widgetAccentable()` in the colour of the face |
| The Smart Stack, in full colour | `containerBackground(for: .widget)` | `theme.text` and `theme.accent` |

1. **Take colours only from `ComplicationColors`,** which chooses the row, and is nil where the system tints. Theme
   colours on a face are an exception to native-design, which keeps them off the Lock Screen **(ours)**. Colour is never
   the only sign of something, because many people tint every complication.
2. **`widgetAccentable()` shows more here.** On the iPhone both groups are white, or the accented one is a little
   fainter. On most faces it takes the face's colour. X-Large does the opposite, and some faces colour both. So mark one
   thing, and let it read well either way: the countdown, or the favourite in the standings. In the corner it is the
   session's name, because the countdown is in the label.
3. **Pictures lose their colours** on a tinted face: watchOS ignores `.fullColor`. So no car or team colour is
   needed to understand a complication. No flags on the watch at all **(ours, asked for)**.
4. **In the Smart Stack, use the theme's field.** Apple asks for a background that people recognise, and black is only
   the default. The field and the text change together: Tangerine, Blueberry and Workshop have light fields, and white
   text cannot be read on them. No pattern under it, because text covers all of it **(ours)**.
5. **Never fill a large area on a face.** Glass is the system's: do not draw it.

## The Smart Stack

1. **Say when it matters,** with `relevance()` of the timeline provider and `RelevantContext.date(interval:kind:)`.
   `TimelineEntry.relevance`, with its score, does nothing on the watch.
2. **Be sparing.** From an hour before a session until its usual end, not the whole weekend **(ours)**. Something that
   is always relevant never is. `.scheduled` ranks higher than `.default`, and `.informational` lower.
   `SeasonStore.sessionWindows(from:)` has the times. The system asks from time to time, so
   call `invalidateRelevance(ofKind:)` when a new calendar is saved.
3. **Start with a timeline.** That is Apple's advice for an app that is also on iOS, and people can pin or add that
   kind. Apple also suggests a second widget with a `RelevanceConfiguration`, which appears only when it is relevant and
   can show several things at once. Not for now **(ours)**. If it comes, `associatedKind(_:)` prevents doubles.
4. **Three lines of text** is Apple's own layout for a widget made of words. No more than that.

## Staying up to date

1. **The countdown costs nothing.** The system counts. A timeline entry is only for a real change, as in
   `dailyUpNexts`, and entries are at least about 5 minutes apart.
2. **The watch fetches for itself,** with the iPhone's client, cache, schedule and limits, in its own App Group. Apple
   calls WatchConnectivity an extra, never the only way, because the iPhone can be away.
3. **The iPhone sends what only it knows,** the theme, the favourites and the big races' switch: `WatchLink` sends them
   and `PhoneLink` receives. `updateApplicationContext` is right for that. The newest replaces what is waiting, and it
   works while the watch is out of reach.
4. **`transferCurrentComplicationUserInfo` is not used.** It has priority, 50 times a day, for a complication on the
   active face, and **new in watchOS 27: it works with WidgetKit.** Older articles say that it does not. The theme and
   the favourites do not need it. A moved start might: the watch now finds it at its next fetch. But `PLAN.md` decided
   against a second way for the same data, so ask the owner first.
5. **Finish every background task.** One left open uses up the time, and the app is then ended.
6. **Show what you have, and say how old it is** if that matters. Never hide old data behind a placeholder.
7. **No push.** It needs a server, and this app has none.

## The app

1. **Open on the answer.** The first screen is the next session, with no list to choose from.
2. **Pages that the Digital Crown turns:** a `TabView` with `.tabViewStyle(.verticalPage)`. First the next session, then
   the weekend, then the standings: three and no more **(ours, asked for)**. Aim for one screen a page. Apple suggests
   that one that scrolls comes at the end.
3. **At most one level deeper (ours).** Apple says as shallow as possible. A large title only on a root screen, and none
   where there is a back button.
4. **The Crown and touch both work** for everything. System lists, tabs and scroll views do that by themselves. Scroll
   down, not sideways.
5. **Double tap** already turns pages and scrolls. Do not set a `.primaryAction` on a page that does either.
6. **Targets** are 44 pt high, and 28 pt at the very least. A button is as wide as the screen, and at most two with text
   stand side by side. Corner buttons go in the toolbar.
7. **Black behind, colour with a meaning.** watchOS has no light mode. Lists stay on black with the system's rows, where
   the theme is only the tint: "Under way" and "Next" are words in it, and not a filled row. Only the first page has the
   theme's field and pattern **(ours, asked for)**, with `containerBackground(for: .tabView)` and never a filled
   rectangle. The system's text and the clock are white and some fields are light, so that page sets
   `toolbarColorScheme`.
8. **Margins:** the system's own, `scenePadding` or `padding(.horizontal)`, not numbers. Leave the safe area only when
   you must, as for a background. On a larger watch, make things larger and do not add more.
9. **Text** grows up to the third accessibility size. Lists scroll then. The first page does not, so it drops the car
   and its text is as large as the screen allows.
10. **Few rows:** what matters now, as in the standings: four, of which the last is a favourite from further down, then
    the rest behind a link.

## Always On

Every watch that runs watchOS 27 has it, also the SE 3. The wrist goes down, and the app or the face stays on, dimmed.
This holds for complications too. They need no code for it here: the system dims the text and shows `12:33:––` for a
timer.

1. **The layout stays the same.** What remains does not move. Seconds, pictures and large fills may go.
2. **Take the field away** with `isLuminanceReduced`. The system only dims it to a bit over half, so an orange page
   still lights the whole screen, and dark text on it is hard to read. The first page is light text on black there, with
   the countdown in the theme's tint.
3. **Set the colour of live text on the `Text` itself,** before any other modifier. `Text(.currentDate, format:)` keeps
   a colour that comes from around it when that one changes, so the countdown stayed dark on the black page.
4. **Seconds may stop.** The app then gets about one update a minute, so the countdown has to be right without them.
   Use `Text` that the system keeps up to date, or `TimelineView(.everyMinute)` or `.explicit` with the time from its
   context, never `.now`: the system asks for views up to 5 minutes ahead.
5. **Nothing here is private,** so nothing is hidden.

## Alarms and notifications

The watch already mirrors the iPhone's alarms and notifications. The watch app sends none of its own, or both would
come. `PLAN.md` says who plans them. A mirrored notification must make sense from its title alone, because the first
look is brief.

## Left to refine

The app and its complications are built. `PLAN.md` has the decisions, under "The Apple Watch": keep what was asked for.
Compared with Apple's guidance, from reading the code and not on a watch, these are left.

1. **Text under 12 pt for big races.** In the round shape the name is 10 pt and may shrink to 70%, because "Bathurst"
   is too wide for more: it needs shorter names. The wide shape's 14 pt lines may shrink to 75%.
2. **The top of Infograph** has room for the race along the dial, with `showsWidgetLabel`.
3. **The icon,** a question for the owner. The watch cuts it to a circle, where the car and the painted name only just
   fit, off the middle. Apple wants the subject in the middle and no unneeded words. The car alone would be clearer,
   made by `design/recolor.py`.

Take away what you have settled from this list, in the same pull request, and correct the rules above.

Out of scope, as in `PLAN.md`: Live Activities. Controls are no use either: there is nothing here to switch.

## Checklist

`ComplicationTests` and `WatchScreenTests` draw and measure the views at the sizes of the smallest and the largest
watch. Only a watch simulator has the watch's type, so run them there too. No test draws the corner or the inline shape:
look at those on a face. Then look at everything on the **smallest (40 mm)** and the **largest (49 mm)**:

- [ ] At arm's length, for one second: is the countdown what you read?
- [ ] Each family on a real face: a corner, the top of Infograph, a plain round slot, one line, and the wide one.
- [ ] The longest texts: "Sprint Qualifying", "26 hours, 12 minutes", "Not confirmed", and a time in the 12-hour format.
- [ ] The other states: no start time, under way, season over, and nothing fetched yet.
- [ ] Full colour and a tinted face. In the Smart Stack and on the first page: Lime, and a light field such as
  Workshop.
- [ ] Always On, with the button in the simulator's bar or its lock button, in a light and a dark theme. Does anything
      move? Is the countdown still right?
- [ ] The app with the Crown alone, then with touch alone, then at the largest text size.
- [ ] A tap on each complication opens what it shows, also when the app was closed.
- [ ] VoiceOver says each complication as one sentence.
- [ ] Airplane Mode on the first launch: is there still an answer?

**Only a real watch can show** how often the system reloads a complication, what the Smart Stack suggests, and
`transferCurrentComplicationUserInfo`, which the simulator does not support. Say so in the pull request, and ask the
owner. WidgetKit Developer Mode, in Settings → Developer, lifts the limits while you test.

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
- [Accessory widgets and complications](https://developer.apple.com/documentation/widgetkit/creating-accessory-widgets-and-watch-complications)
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
