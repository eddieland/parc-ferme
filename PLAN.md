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
| Look, part 2 | The app icon in each theme, the theme picker and a themed widget | Done |

## The next pull requests

**2. Data.** Models, API client, disk cache, and a 2027 calendar bundled with the app. Tested for sprint weekends, daylight saving changes, missing times, cancelled races, the off-season and offline use.

**3. Next-session widget.** A live countdown, in small, medium and Lock Screen sizes, in the chosen theme.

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

From PR 1 and the themes step, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** SwiftUI and WidgetKit, iOS 26 or later, no backend, no analytics, no third-party runtime dependency without a strong reason, XcodeGen with the project file not committed, and data shared through an App Group.
- **iPhone only**, in portrait and landscape.
- **Names live in `Config/App.xcconfig`.** The widget's ID is the app's plus `.widgets`; the App Group is `group.` plus the app's ID. Code reads them through `AppIdentity`, from each bundle's Info.plist. `ParcFerme` in target and folder names is the codename and is never shown to a user.
- **Signing stays out of the repository.** `Config/Local.xcconfig`, ignored by git, holds the team ID and is included last, so it can also override the bundle ID.
- **`swift format` is the one tool for formatting and lint.** It comes with Xcode, so there is nothing to install. Its version follows Xcode's: CI lints with Xcode 27.3, and another version may disagree.
- **Swift 6 language mode**, with package tools version 6.2, the first that knows iOS 26.
- **The shared package also builds for macOS**, only so that its tests run in seconds with `make test-kit`. `make test` runs them again in the simulator.
- **CI builds and lints on `xcode-27`, and tests on `macos-26`** with Xcode 26.6 and iOS 26.5, so both the newest SDK and the oldest supported iOS are covered. A booted simulator overloads the `xcode-27` image ([runner-images#15553](https://github.com/actions/runner-images/issues/15553)). CI signs nothing with an identity: the device build is unsigned, and the simulator build is signed ad hoc, which the App Group needs.
- **The next-session widget keeps the kind `NextSession`.** iOS matches widgets already on a Home Screen by it, so PR 3 should fill in the same widget.
- **Asked for: an icon of a car under a white sheet, and colour themes that change it.** Twelve themes, named for their look, with one emoji among them. Lime is the default. [design/README.md](design/README.md) has the idea, what was dropped, and how to remake the files.
- **A theme is one entry in `Theme.all`**, in the package. Its ID is saved on the device and is part of file names, so it never changes. An unknown ID gives Lime.
- **The choice is saved in the App Group's `UserDefaults`**, through `ThemeStore`, and the app then reloads the widgets.
- **The app icon follows the theme, with a switch to keep it Lime.** iOS shows an alert at each icon change, so the app sets an icon only when it differs from the current one.
- **Contrast is tested.** Text and accent on a theme's field, and its light and dark tints on the system backgrounds, are at least 4.5:1.
- **Icons compile in through `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`**, so a new one needs no list. iOS derives their dark, clear and tinted looks.
- **The cut-out cars are files in the package**, so the app and the widget extension each carry a copy: about 2 MB each. They are read with ImageIO, because SwiftUI's `Image(_:bundle:)` finds only pictures in an asset catalog.

## Open

- **Artwork.** [`design/CATALOGUE.md`](design/CATALOGUE.md) shows the pictures ready to use: small objects, scenes, sample race settings, and five stages of the sheet coming off as a countdown. The countdown could suit the next-session widget in PR 3. Whether and where to use any of them is undecided.
- **Final name.** Change it in `Config/App.xcconfig` only. A new bundle ID makes a new app, with an empty App Group, so settle that before the app holds anything worth keeping.
- **App Store launch.** Undecided, and tied to the API's non-commercial terms above. It would also need a privacy manifest that declares `UserDefaults`, and a decision on the icon, which may not be protected by copyright ([design/README.md](design/README.md)).
- **Nothing on GitHub makes a merge wait for `ci-passed`.** It is not a required check on `main`; making it one is a repository setting, and the owner's call.
- **A run on a real iPhone.** Not done yet: it needs the owner's Apple developer account.

## Notes for PR 2

- Put the models, client and cache in `Packages/ParcFermeKit`, with their tests beside them, and keep the disk cache in `AppIdentity.current.sharedContainerURL`. That is nil in a build without the App Group entitlement.
- In `swift test` there is no app bundle, so `AppIdentity.current` stops the process. Pass the cache folder, the clock and the network in as parameters.
- The home screen and the widget both say "No calendar yet". Replace that text when there is data to show; the widget itself is PR 3.
- Files bundled with the package go in its `Resources` folder and are read through `Bundle.module`.

## Notes for PR 3 to 5

- Read the theme with `ThemeStore.shared.theme` when making a timeline entry, as `NextSessionProvider` does.
- Use `ThemeBackground` in `containerBackground`, and `ThemeCar` where there is room. On a square widget the pattern is at the bottom, so keep text at the top; on a wide one it is on the right, so keep text on the left.
- Put `theme.text` and `theme.accent` only on `theme.field`. Where `showsWidgetContainerBackground` is false (tinted and clear Home Screens, StandBy), use `.primary`: some themes have dark text.
- The app's theme screen previews the widget with `NextSessionCard`, the same view the widget uses. Keep it that way.
