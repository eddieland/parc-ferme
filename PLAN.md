# Plan

An iPhone app that shows the Formula 1 season calendar, the next session with a live countdown, and the standings, mostly as Home Screen and Lock Screen widgets. It is for its owner's own use; an App Store launch is possible but undecided. "Parc Ferme" is only a codename.

**Done when** the app runs on the owner's iPhone and the widgets show the right next session and countdown in local time, also offline after the first sync.

## Status

Each step is one pull request, done in a fresh session that starts from this repository alone. The numbers are this plan's, not GitHub's.

| PR | What it brings | Status |
| --- | --- | --- |
| 1 | The project: app screen, placeholder widget, tests, lint, CI, docs | Done |
| 2 | Models, API client, disk cache and a bundled 2027 calendar | Next |
| 3 | The next-session widget | |
| 4 | Weekend schedule and season calendar widgets | |
| 5 | The standings widget | |
| 6 | Local notifications before sessions | |
| Look, part 1 | Colour themes in the shared package | Done |
| Look, part 2 | The app icon in each theme, the theme picker and a themed widget | Next; can run beside PR 2 |

## The next pull requests

**2. Data.** Models, API client, disk cache, and a 2027 calendar bundled with the app. Tested for sprint weekends, daylight saving changes, missing times, cancelled races, the off-season and offline use.

**3. Next-session widget.** A live countdown, in small, medium and Lock Screen sizes.

**4. Weekend schedule and season calendar widgets.** Medium and large.

**5. Standings widget.** Drivers and constructors.

**6. Notifications.** Local notifications before sessions, with a toggle per session type, within the iOS limit on pending notifications.

## Rules for all of them

- Countdowns use system-updating date text, not frequent timeline reloads.
- The app itself stays minimal: a season list, settings, and widget previews.
- Times are stored in UTC and shown in the device's time zone.
- Unpublished session times are marked TBC and never guessed.
- Every pull request that changes the UI carries simulator screenshots in light and dark.
- Design is original: no Formula 1 logos, fonts or artwork, and nothing copied from another app.

**Out of scope:** live timing, Live Activities, news, accounts, Android, Apple Watch.

## Data

The source is the [Jolpica API](https://github.com/jolpica/jolpica-f1), `https://api.jolpi.ca/ergast/f1/`. It needs no key. Cache it on disk and fetch sparingly.

As of 2026-12-23:

- **Limits:** 4 requests a second and 500 an hour without a token, due to go down. On HTTP 429, wait at least as long as `Retry-After` says. ([rate limits](https://github.com/jolpica/jolpica-f1/blob/main/docs/rate_limits.md))
- **User agent:** a custom one is required, with the app's name and version. ([docs](https://github.com/jolpica/jolpica-f1/blob/main/docs/README.md))
- **Paths** end in `/` or `.json`. A page holds 30 results by default and 100 at most (`?limit=100`).
- **Terms:** non-commercial use only, and the data is under CC BY-NC-SA 4.0, so the app must credit it, and the MIT license here does not cover it. A paid launch needs the API owners' permission or another source. ([TERMS.md](https://github.com/jolpica/jolpica-f1/blob/main/TERMS.md))
- **The 2027 season is still empty** (`2027/races/` returns no races). PR 2 therefore bundles the 2027 calendar from an official Formula 1 or FIA page, cites it, and prefers the API once it has the season.
- **Shape of `2026/races/?limit=100`:** 23 races. Each has `date` and `time` for the race, and an object with `date` and `time` for each other session. 17 have `FirstPractice`, `SecondPractice`, `ThirdPractice` and `Qualifying`; the 6 sprint weekends have `FirstPractice`, `SprintQualifying`, `Sprint` and `Qualifying`. Times look like `07:00:00Z`. Numbers such as `round` and `total` are strings.
- **Cancelled races disappear.** The API drops the race's round number and renumbers the later rounds ([jolpica-f1#344](https://github.com/jolpica/jolpica-f1/pull/344)), and no field in `races/` marks a cancellation. So `round` is not a stable ID: do not use it alone to match the API against the bundled calendar or an older cache.

## Decisions

From PR 1, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** SwiftUI and WidgetKit, iOS 26 or later, no backend, no analytics, no third-party runtime dependency without a strong reason, XcodeGen with the project file not committed, and data shared through an App Group.
- **iPhone only**, in portrait and landscape.
- **Names live in `Config/App.xcconfig`.** The widget's ID is the app's plus `.widgets`; the App Group is `group.` plus the app's ID. Code reads them through `AppIdentity`, from each bundle's Info.plist. `ParcFerme` in target and folder names is the codename and is never shown to a user.
- **Signing stays out of the repository.** `Config/Local.xcconfig`, ignored by git, holds the team ID and is included last, so it can also override the bundle ID.
- **`swift format` is the one tool for formatting and lint.** It comes with Xcode, so there is nothing to install. Its version follows Xcode's: CI lints with Xcode 27.3, and another version may disagree.
- **Swift 6 language mode**, with package tools version 6.2, the first that knows iOS 26.
- **The shared package also builds for macOS**, only so that its tests run in seconds with `make test-kit`. `make test` runs them again in the simulator.
- **CI builds and lints on `xcode-27`, and tests on `macos-26`** with Xcode 26.6 and iOS 26.5, so both the newest SDK and the oldest supported iOS are covered. A booted simulator overloads the `xcode-27` image ([runner-images#15553](https://github.com/actions/runner-images/issues/15553)). CI signs nothing with an identity: the device build is unsigned, and the simulator build is signed ad hoc, which the App Group needs.
- **The next-session widget keeps the kind `NextSession`.** iOS matches widgets already on a Home Screen by it, so PR 3 should fill in the same widget.

From the look, 2026-12-23. Asked for by the owner:

- **Colour themes.** Each has a main colour, an accent and a pattern, and the app, its widgets and its icon are to follow the chosen one. Lime is the default.
- **Themes are named for their look.** Only one name has an emoji.
- **The themes live in `ParcFermeKit`.** `Theme.all` lists them, `ThemeStore.shared` holds the choice in the App Group, and `ThemeBackground` and `ThemeCar` draw them. Views take their colours from there. A theme's `id` is saved on the device, so it never changes.

## Open

- **App icon.** There is none yet, so iOS shows a blank one. It must be original.
- **Scenes.** [`Design/scenes`](Design/scenes/README.md) has six pictures of the car for empty screens and special days, and an idea for using the sheet as a countdown. Whether and where to use them is undecided.
- **Final name.** Change it in `Config/App.xcconfig` only. A new bundle ID makes a new app, with an empty App Group, so settle that before the app holds anything worth keeping.
- **App Store launch.** Undecided, and tied to the API's non-commercial terms above.
- **Nothing on GitHub makes a merge wait for `ci-passed`.** It is not a required check on `main`; making it one is a repository setting, and the owner's call.
- **A run on a real iPhone.** Not done yet: it needs the owner's Apple developer account.

## Notes for PR 2

- Put the models, client and cache in `Packages/ParcFermeKit`, with their tests beside them, and keep the disk cache in `AppIdentity.current.sharedContainerURL`. That is nil in a build without the App Group entitlement.
- In `swift test` there is no app bundle, so `AppIdentity.current` stops the process. Pass the cache folder, the clock and the network in as parameters.
- The home screen and the widget both say "No calendar yet". Replace that text when there is data to show; the widget itself is PR 3.
- Files bundled with the package need `resources:` in `Package.swift` and are read through `Bundle.module`.
