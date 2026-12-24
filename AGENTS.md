# AGENTS.md

An iPhone app with an Apple Watch app (SwiftUI, WidgetKit, iOS and watchOS 26+) for the Formula 1 season. Read
[PLAN.md](PLAN.md) first: it has the scope, the decisions, and what your pull request should contain.

Build for iOS 27 and watchOS 27, and spend no time on supporting 26: no workarounds, fallbacks, designs or extra checks
for it. The minimum version and CI stay as they are for now. Use no iOS 26 or watchOS 26 simulator, also not to
compare. What those of 27 cannot show goes on the list for the owner's phone, in PLAN.md under "Open". If CI fails only
because of 26, take the simplest way out and say so.

## Commands

```sh
make tools      # installs the pinned XcodeGen and SwiftLint into .tools/; the others below do it when needed
make project    # writes ParcFerme.xcodeproj; again after adding or removing a file, or editing project.yml
make build      # Release build for a device, unsigned, with the watch app inside
make test-kit   # the shared package's tests, on the Mac, and those that read the app of the last `make build`
make test       # all that a simulator can run: minutes, and seldom needed; SIMULATOR='iPhone 17,OS=27.2' picks one
make lint       # what CI checks, in about 2 seconds
make format     # fixes the layout and the simple lint findings; build again after it
```

One after the other: two `make` commands at once clash over the project file.

## Where things go

- `Config/App.xcconfig`: the display name and the bundle ID. The other IDs and the App Group derive from it.
- `project.yml`: targets and build settings. The `.xcodeproj` is generated: never edit or commit it.
- `Packages/ParcFermeKit`: code shared by the app and the widgets, with its tests. It must also build for macOS, so that
  `make test-kit` works, and for watchOS.
- `design`: original artwork at full quality, not built into the app. `design/CATALOGUE.md` shows what there is. To skip
  downloading it, clone with `--filter=blob:none --sparse`, then run
  `git sparse-checkout set --no-cone '/*' '!/design/'`.
- `docs`: proposals. `PLAN.md` says what was decided.
- Themes: colours and names in `Theme.swift` in the package; the icons and the Lime cars are made by
  `design/recolor.py`, never by hand. `CarImage.swift` repaints the cars for the other themes.
- Notifications and alarms: `Reminders` in the package decides what is pending, and `App/Reminders` passes it to iOS.
  Change the rules only in `ReminderPlan`.
- What may show of the standings: `ResultCover.swift`. A result stays covered until the person lifts it, so take
  standings only from `SeasonStore.standings`, and test each new way of showing them in `ResultCoverTests`.
- Great races of other series: `big-races.json` in the package's resources. Once a year, replace it with the next
  year's. Read each date and time on the organiser's own page and write it as it stands there, with that page and the
  day you read it. Leave out what you cannot confirm: a wrong date is worse than none. `BigRace` refuses an entry that
  is incomplete or cannot be right, and a test refuses one in the week of a Grand Prix, unless it is `followersOnly`: a
  race that only those see who follow its `series`. Never change a race's name
  within its year: a reminder that somebody asked for belongs to that name. If a race is cancelled, keep its entry and
  add `"cancelled": true`. The tests in `FollowedSeriesTests` and `SeriesSeasonTests` that name that race of 2027 then
  fail, and are to be changed with it.
- Team marks: `team-marks.json` in the package's resources, and `TeamMark` draws them all. Never draw one by hand. A
  team without a line there gets a grey mark from its ID and name, so a new team needs nothing. To give it a colour, add
  one line: the API's ID, the first season, the last one if it is over, the code, the pattern, the colour, and the
  source that names it. When a team changes its name, owner or colours, end its line and add another. Leave the colour
  out if the sources do not agree, or if it was a tobacco sponsor's. The tests refuse two teams of one season with the
  same code, or with colours and patterns that look alike.
- `App`, `Widgets`: the iPhone's targets. `Watch`, `WatchWidgets`: the watch app and its complications, which the iPhone
  app carries. `AppTests`: only what the running app alone can tell. A test that can run on the Mac goes in the package,
  also one of the app's property lists: `BuiltAppTests`.
- `.claude/skills/native-design`: what a widget or a screen must look like, from Apple's published guidelines. Read it
  before you change one, and go through its checklist after.
- `.claude/skills/native-watch`: the same for the watch app, its complications and the Smart Stack.

## Checks

- `make lint` runs swift-format (layout), SwiftLint (mistakes, accessibility, and the rules below that a tool can
  check), `scripts/check-identity.sh` (names, IDs, property lists), and rumdl, editorconfig-checker, actionlint and
  zizmor. Do not lay out code by hand: run `make format`.
- Every warning is an error, in the lint and in the compiler. Fix the cause. If a rule is wrong for one line, write
  `// swiftlint:disable:next rule_name - the reason`; if it is wrong everywhere, turn it off in `.swiftlint.yml` with a
  comment that says why.
- A new convention that a tool can check belongs in `custom_rules` in `.swiftlint.yml`, with a message that says what to
  do instead.
- No tool finds dead code, or text that cannot be translated because it goes through a `String` first. Look for them.

## Rules

- **This repository is public.** Keep out team IDs, signing files, secrets, and anything about a person's computer: its
  name, user, paths or setup. That covers files, commits, screenshots and pull request text.
- Never write the app's name or an ID in code: read them from `AppIdentity`.
- **What may be drawn or shown for a team, a driver, a sponsor, the FIA, Formula 1 or another series.** It holds
  everywhere: in code, in the history of this repository, in screenshots and on store pages.
  - Not allowed: a logo, crest or emblem, not redrawn or simplified either. A typeface of a team or of a series. A whole
    livery, or a full colour scheme that people know. A sponsor's design, tobacco least of all. A driver's own number
    logo.
  - Fine: names, codes and plain numbers, in the app's own type. One main colour as a small patch. Patterns of our own.
- All design is original, and nothing is copied from another app. Describe features on their own merits, never against
  another product.
- Themes are named for their look. Describe them by their colours and pattern only.
- No backend, no analytics, and no third-party runtime dependency without a strong reason, recorded in `PLAN.md`.
- Store times in UTC and show them in the device's time zone. An unpublished time is "TBC", never a guess.
- Tests never use the network: they pass in their own server, clock and folder.
- Countdowns use system-updating date text, not frequent timeline reloads.
- Pin GitHub Actions by commit, give each job only the permissions it needs, and add every new job to the `needs` of
  `ci-passed`.

## How to work

- One pull request per step of the plan, on a branch, opened as a draft. Commit as `e@eddie.land`
  (`git config user.email e@eddie.land` in the clone).
- Before opening it, always run `make lint`, `make build` and `make test-kit`. Use a simulator once, and only when the
  change can only be seen there: a new screen, a widget's look, permissions. No long random runs, and no several rounds.
  Say in it what changed, what you checked and what you could not.
- CI does those three on a pull request, and runs `make test` in a simulator only on `main`. For a change that needs it
  before the merge, start it by hand, `gh workflow run ci.yml --ref <branch>`, and wait for that run too: the pull
  request's own `ci-passed` leaves the simulator out. Without it, nothing checks before a merge:
  - text in the iPhone's own type and in larger sizes, which the Mac does not draw, and the flag in the calendar widget;
  - that the app starts, reaches its App Group and finds its bundled calendar;
  - that the package's tests pass on iOS, and that Xcode 26.6 can build them and the app;
  - code in `#if DEBUG`, in `AppTests`, and in the tests' `#if` for iOS.
- If the last run on `main` is red, the next session fixes that first, before its own work.
- A pull request that changes the look carries a before and an after, in one theme on one iPhone, and one more picture
  only for a state that is really different: four at most. The tests that draw and measure the cards cover the other
  themes and sizes. Attach pictures with `gh pr create --attach`; never commit them. For a Home Screen shot, make a new
  simulator (`xcrun simctl create`) and delete it after: one in use may show other apps.
- A fresh reviewer that did not write the change reads the diff, with one pass only for private details. Settle its
  findings.
- Merge only if the owner asked you to, and only once the review is settled and `ci-passed` is green: GitHub does not
  check the review. Use `gh pr merge --squash --author-email e@eddie.land`; without the flag, the commit carries the
  account's own address.
- Stop and ask the owner when you need their Apple developer account, signing, or a check on their phone.
- Update `PLAN.md` in the same pull request: the status, new decisions, and what the next session needs. Nothing else is
  carried over.
