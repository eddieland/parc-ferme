# Plan

An iPhone app that shows the Formula 1 season calendar, the next session with a live countdown, and the standings,
mostly as Home Screen and Lock Screen widgets. It is for its owner's own use; an App Store launch is possible but
undecided. "Parc Ferme" is only a codename.

**Done when** the app runs on the owner's iPhone and the widgets show the right next session and countdown in local
time, also offline after the first sync.

## Status

Each step is one pull request, done in a fresh session that starts from this repository alone. The numbers are this
plan's, not GitHub's.

| PR | What it brings | Status |
| --- | --- | --- |
| 1 | The project: app screen, placeholder widget, tests, lint, CI, docs | Done |
| 2 | Models, API client, disk cache and a bundled 2027 calendar | Done |
| 3 | The next-session widget | Next |
| 4 | Weekend schedule and season calendar widgets | |
| 5 | The standings widget | |
| 6, part 1 | Local notifications before sessions, and the settings screen | Done |
| 6, part 2 | Alarms for sessions outside waking hours | Next |
| Look, part 1 | Colour themes in the shared package | Done |
| Look, part 2 | The app icon in each theme, the theme picker and a themed widget | Done |
| Look, part 3 | The car's sheet comes off as race day gets closer: five stages in every theme | Done |
| Checks | A strict compiler, SwiftLint, and one `make lint` for every file | Done |

## The next pull requests

**3. Next-session widget.** A live countdown, in small, medium and Lock Screen sizes, in the chosen theme.

**4. Weekend schedule and season calendar widgets.** Medium and large.

**5. Standings widget.** Drivers and constructors.

**6, part 2. Alarms.** For a session that someone follows and that starts outside their waking hours, the app offers a
real alarm, and never sets one without a yes.

## Rules for all of them

- Countdowns use system-updating date text, not frequent timeline reloads.
- The app itself stays minimal: a season list, settings, and widget previews.
- Times are stored in UTC and shown in the device's time zone.
- Unpublished session times are marked TBC and never guessed.
- Every pull request that changes the UI carries simulator screenshots in light and dark.
- Design is original: no Formula 1 logos, fonts or artwork, and nothing copied from another app.

**Out of scope:** live timing, Live Activities, news, accounts, Android, Apple Watch.

## Data

The source is the [Jolpica API](https://github.com/jolpica/jolpica-f1), `https://api.jolpi.ca/ergast/f1/`. It needs no
key. Cache it on disk and fetch sparingly.

As of 2026-12-23:

- **Limits:** 4 requests a second and 500 an hour without a token, due to go down. On HTTP 429, wait at least as long as
  `Retry-After` says. ([rate limits](https://github.com/jolpica/jolpica-f1/blob/main/docs/rate_limits.md))
- **User agent:** a custom one is required, with the app's name and version.
  ([docs](https://github.com/jolpica/jolpica-f1/blob/main/docs/README.md))
- **Paths** end in `/` or `.json`. A page holds 30 results by default and 100 at most (`?limit=100`).
- **Terms:** non-commercial use only, and the data is under CC BY-NC-SA 4.0, so the app must credit it, and the MIT
  license here does not cover it. A paid launch needs the API owners' permission or another source.
  ([TERMS.md](https://github.com/jolpica/jolpica-f1/blob/main/TERMS.md))
- **The 2027 season is still empty** (`2027/races/` returns no races), so the app has its own 2027 calendar until then.
  See the decisions from PR 2.
- **Shape of `2026/races/?limit=100`:** 23 races. Each has `date` and `time` for the race, and an object with `date` and
  `time` for each other session. 17 have `FirstPractice`, `SecondPractice`, `ThirdPractice` and `Qualifying`; the 6
  sprint weekends have `FirstPractice`, `SprintQualifying`, `Sprint` and `Qualifying`. Times look like `07:00:00Z`.
  Numbers such as `round` and `total` are strings.
- **Cancelled races disappear.** The API drops the race's round number and renumbers the later rounds
  ([jolpica-f1#344](https://github.com/jolpica/jolpica-f1/pull/344)), and no field in `races/` marks a cancellation. So
  `round` is not a stable ID.
- **Another endpoint does mark them:** `https://api.jolpi.ca/f1/alpha/core/rounds/?year=2026&is_cancelled=true`. It is
  an alpha version and can change. For 2026 it lists only Saudi Arabia.
- **A race can move and stay the same race.** In 2026 Bahrain went to Sepang in October, and `races/` calls it "Bahrain
  Grand Prix in Malaysia", with the circuit `sepang`.
- **`date` and `time` are in UTC**, so the Las Vegas race has Sunday's date. What `date` means when `time` is missing is
  not documented.

## Decisions

From PR 1 and the themes step, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** SwiftUI and WidgetKit, iOS 26 or later, no backend, no analytics, no third-party runtime dependency
  without a strong reason, XcodeGen with the project file not committed, and data shared through an App Group.
- **iPhone only**, in portrait and landscape.
- **Names live in `Config/App.xcconfig`.** The widget's ID is the app's plus `.widgets`; the App Group is `group.` plus
  the app's ID. Code reads them through `AppIdentity`, from each bundle's Info.plist. `ParcFerme` in target and folder
  names is the codename and is never shown to a user.
- **Signing stays out of the repository.** `Config/Local.xcconfig`, ignored by git, holds the team ID and is included
  last, so it can also override the bundle ID.
- **`swift format` is the one formatter.** It comes with Xcode, so there is nothing to install. Its version follows
  Xcode's: CI lints with Xcode 27.3, and another version may disagree.
- **Swift 6 language mode**, with package tools version 6.2, the first that knows iOS 26.
- **The shared package also builds for macOS**, only so that its tests run in seconds with `make test-kit`. `make test`
  runs them again in the simulator.
- **CI builds and lints on `xcode-27`, and tests on `macos-26`** with Xcode 26.6 and iOS 26.5, so both the newest SDK
  and the oldest supported iOS are covered. A booted simulator overloads the `xcode-27` image
  ([runner-images#15553](https://github.com/actions/runner-images/issues/15553)). CI signs nothing with an identity: the
  device build is unsigned, and the simulator build is signed ad hoc, which the App Group needs.
- **The next-session widget keeps the kind `NextSession`.** iOS matches widgets already on a Home Screen by it, so PR 3
  should fill in the same widget.
- **Asked for: an icon of a car under a white sheet, and colour themes that change it.** Twelve themes, named for their
  look, with one emoji among them. Lime is the default. [design/README.md](design/README.md) has the idea, what was
  dropped, and how to remake the files.
- **Asked for: the app's name on the icon,** painted on the ground beside the car. It cannot be read at the smallest
  sizes, such as in Settings.
- **A theme is one entry in `Theme.all`**, in the package. Its ID is saved on the device and is part of file names, so
  it never changes. An unknown ID gives Lime.
- **The choice is saved in the App Group's `UserDefaults`**, through `ThemeStore`, and the app then reloads the widgets.
- **The app icon follows the theme, with a switch to keep it Lime.** iOS shows an alert at each icon change, so the app
  sets an icon only when it differs from the current one.
- **Contrast is tested.** Text and accent on a theme's field, and its light and dark tints on the system backgrounds,
  are at least 4.5:1.
- **Icons compile in through `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`**, so a new one needs no list. iOS
  derives their dark, clear and tinted looks.
- **The cars are five Lime pictures in the package**, one for each stage of the sheet, repainted in the theme's colour
  when drawn. The app and the widget extension each carry a copy: about 1.6 MB each. They are read with ImageIO, because
  SwiftUI's `Image(_:bundle:)` finds only pictures in an asset catalog.

From the sheet countdown (Look, part 3), 2026-12-23. Defaults.

- **The stage follows the date where the viewer is:** nose from 21 days before race day, halo from 7, nearly off from
  the first day of the weekend, and uncovered on race day. When the race starts, the sheet goes back on for the next
  one.
- **A repainted car takes about 5 ms**, measured on a Mac, and the last few are kept in memory: five in the widget, and
  one for each theme in the app, whose theme screen shows them all.

From PR 2, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** an official and cited 2027 calendar, the API first once it has the season, matching on something
  steadier than the round, "cancelled" only when it is certain, one function for the next session that needs no network,
  and at most a few requests a day.
- **The bundled calendar has real start times.** The FIA published every session's time on 2026-12-09, after this plan
  was written. All 24 dates and 10 Sprints agree between
  [Formula 1](https://www.formula1.com/en/latest/article/formula-1-reveals-calendar-for-2027-season-with-10-sprint-events.5J8ePLyjRuMyWEIDNUKgY4)
  and [the FIA](https://www.fia.com/news/2027-fia-formula-one-world-championship-calendar-announced). All 120
  [start times from the FIA](https://www.fia.com/events/fia-formula-one-world-championship/season-2027/2027-fia-formula-1-start-times),
  changed to UTC, agree with [Formula 1's race pages](https://www.formula1.com/en/racing/2027). Türkiye is "subject to
  FIA circuit homologation", and the list says so. The file was made once by hand: there is no script to run again.
- **Races are matched by event name, then by circuit**, then by the nearest date if two fit. The event name is what
  comes before "Grand Prix". A race that changes both counts as another race.
- **The API wins on everything it says.** The published calendar only adds the venue's time zone, a note, a time that
  the API leaves out for the same date, and the rest of the weekend while the API lists the race alone. If it lists some
  other sessions, the missing ones stay out: they may have been dropped. For a race that moved to another circuit,
  nothing is added.
- **Cancelled means that the API's own flag says so.** A race that is only missing from the list is shown as "Not
  confirmed". The app asks for the flag only while a race that is still to come is missing, as one more request.
- **How often it asks:** once a day, or twice from four days before a session. After a failure it waits six hours, or
  longer if `Retry-After` says so, up to a week. Being offline does not count. The time is on disk, so launches do not
  add requests.
- **The cache keeps the API's answer as it came**, in the App Group, and the published calendar is added when it is
  read. A new version of the app can so correct its own calendar. A damaged file counts as no file.
- **After the last race** the finished season stays on screen until the next one is known.
- **Dates in the list are the viewer's**, except for a session without a time, which has the date at the venue.

From the checks step, 2026-12-23. Asked for: strict and consistent checks, chosen by trying them on this code. Thirteen
mistakes that an agent could make here were planted, to see which tool finds which.

| Tool | Planted mistakes found | On the code as it was | Time | Used |
| --- | --- | --- | --- | --- |
| Compiler, warnings as errors | 3: shared mutable state, deprecated API, lost error | 1 | in the build | Yes |
| swift-format 6.4.4, every rule | 1: force unwrap | 92, mostly about comments | 0.1 s | Yes, for layout |
| SwiftLint 0.65.1, every rule | 3: force unwrap, no accessibility label, lost error | 1,910, mostly taste | 0.4 s | Yes, 40 rules off |
| Our own rules: `custom_rules`, `check-identity.sh` | 5: colour, name or ID in code, ID in the entitlements, time zone, network in a test | 0 | 0.3 s | Yes |
| SwiftLint `analyze` | 1 of the 4 unused declarations | 0 | 14 s after a clean build | No |
| Periphery 3.8.0 | all 4 unused declarations | 1, which PR 3 needs | 2 s after a build | No |
| SwiftFormat 0.64.8, every rule | not tried | 29 of 30 files to change | 0.2 s | No |

- **The default formatter is good enough, the default lint is not.** swift-format hardly looks beyond layout. SwiftLint
  adds what agents get wrong, and can carry this repository's own rules. SwiftFormat would be a second formatter.
- **Periphery is out** although it is the best at dead code: the free version is
  [archived](https://github.com/peripheryapp/periphery) after 3.8.0 (July 2026) and is now a commercial product.
- **A test checks the widget's extension point.** With a typo there, the app built and passed every test, but iOS would
  not have offered the widget.
- **Nothing checks** for dead code, for text that cannot be translated because it goes through a `String`, or for the
  privacy manifest that the App Store would ask for.

From PR 6, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** a choice for each kind of session and of how long before, permission asked only when notifications are
  turned on, one pure function that decides what is pending, and never more than the 64 that iOS keeps.
- **Defaults:** race, Sprint and qualifying on, practice and Sprint Qualifying off, 15 minutes before. The choices are
  60, 30, 15, 10 and 5 minutes before, or at the start.
- **`ReminderPlan` decides, `ReminderSync` carries it out.** The plan is made from the season, the settings, the record
  of what was pending and the clock. The sync changes only what differs, so it can run at any time.
- **A notification always comes at its normal time, also at night** (asked for). The iPhone's Focus keeps it quiet. The
  hours when someone is awake only decide when part 2 offers an alarm.
- **If the chosen moment has passed, the next shorter choice counts,** so a race that moves forward is still announced.
- **Never twice:** a session that was announced is not announced again, unless it has another start time.
- **A race that is not confirmed is announced, and says so.** A cancelled one and one without a time are not.
- **Refilling.** The usual choices need 58 for the whole 2027 season, so nothing is left out. With every session on it
  is 120, and 64 last more than four months. The app plans again each time it opens and in a background refresh, about
  twice a day if iOS allows it, also while the iPhone is locked. That refresh asks the API and reloads the widget too.
  The last notification planned says that it is the last, at the end of the season too, because the next season may not
  be known.
- **What iOS holds counts, not only the app's own record.** They can differ if the app is ended at a bad moment or iOS
  refuses a change. Before the first unlock after a restart no file can be read, and then nothing is changed.
- **Damaged settings stop nothing.** What is pending stays until the person has read that the settings are reset.
- **The widget does not plan.** It could: in the simulator, a widget extension can add to the app's notifications. But
  two processes would then write one record, and that risks what must never happen: twice, or not at all.
- **What only the next run can fix:** until the app runs again, a notification does not know of a changed time. A flight
  or a clock change does not matter: each comes at a fixed moment, and says how long, not what time.
- **Known limit:** a moment that passes while notifications are off in iOS Settings counts as announced, because the app
  cannot tell it from one that came. Twice would be worse.
- **A Focus or the scheduled summary can hold a notification back,** and that is wanted. So there are no Time Sensitive
  notifications.
- **Background refresh cannot run in the simulator** (`BGTaskScheduler` refuses it). A debug build has a button for it
  in the settings, and one for a test notification. A release build has neither.

## Open

- **Artwork.** [`design/CATALOGUE.md`](design/CATALOGUE.md) shows the pictures ready to use: small objects, scenes and
  sample race settings. The sheet countdown is in the package. Whether and where to use any of them is undecided.
- **Final name.** Change it in `Config/App.xcconfig`, and draw `design/icon-name.png` again, because the icon shows the
  name ([design/README.md](design/README.md)). A new bundle ID makes a new app, with an empty App Group, so settle that
  before the app holds anything worth keeping.
- **App Store launch.** Undecided, and tied to the API's non-commercial terms above. It would also need a privacy
  manifest that declares `UserDefaults`, and a decision on the icon, which may not be protected by copyright
  ([design/README.md](design/README.md)).
- **A run on a real iPhone.** Not done yet: it needs the owner's Apple developer account.

## Notes for PR 3

- **Ask `SeasonStore.shared.nextSession(after:)`.** It reads files only, and works in the widget from the first launch.
  It gives the race, the session and `start`, which is nil when the time is TBC: show `session.time.day(in: .current)`
  then. It returns nil when the season is over and the next one is not known.
- **For the timeline,** ask again with each answer's `until` as the new date. That is the moment a session starts, or,
  without a time, when its day ends at the venue.
- **`race.status` can be `.notConfirmed`.** Say so in the widget rather than counting down as if it were certain. It is
  never `.cancelled`.
- **Only the app fetches** (`SeasonUpdater.live`), when it comes to the front and in the background refresh. When
  `refresh()` returns true, the widget's timelines must be reloaded: `BackgroundRefresh` does that, but the call in
  `App/HomeView.swift` is not there yet. Keep it so that only the app fetches: one `SeasonUpdater` holds the limit, but
  two of them, in the app and the widget, could both ask at the same moment. If the widget must fetch, first put a file
  lock around `last-attempt.json`.
- **Tests must not use the network.** `SeasonUpdater.live` is nil when the app hosts tests. In package tests, use
  `FakeServer` and `TemporaryFolder` from `Samples.swift`.
- **For the car,** use `ThemeCar(theme:stage:)` with `CoverStage(for: next, at: entry.date)`. The next timeline entry is
  due at `next.until` or at `CoverStage.nextChange(for: next, after: entry.date)`, a local midnight, whichever is first.
  Ask for `nextSession` again at that date: `nextChange` looks only at the race, so it also gives midnights after `next`
  has started.
- `NextSessionCard` still says "No calendar yet", in the widget and on the theme screen. Replace it.
- To see a state such as "Cancelled" in a simulator, write a `season-2027.json` in the App Group's
  `Library/Application Support/Season`. Start the app with `SIMCTL_CHILD_TZ=Europe/London` so that screenshots do not
  show your own time zone.

## Notes for PR 3 to 5

- Read the theme with `ThemeStore.shared.theme` when making a timeline entry, as `NextSessionProvider` does.
- Use `ThemeBackground` in `containerBackground`, and `ThemeCar` where there is room. On a square widget the pattern is
  at the bottom, so keep text at the top; on a wide one it is on the right, so keep text on the left.
- Put `theme.text` and `theme.accent` only on `theme.field`. Where `showsWidgetContainerBackground` is false (tinted and
  clear Home Screens, StandBy), use `.primary`: some themes have dark text.
- The app's theme screen previews the widget with `NextSessionCard`, the same view the widget uses. Keep it that way.
