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
make test-kit   # the shared package's tests, on the Mac: seconds
make test       # every test, in a simulator; SIMULATOR='iPhone 17,OS=27.2' picks one
make build      # Release build for a device, unsigned, with the watch app inside
make lint       # what CI checks, in about 2 seconds
make format     # fixes the layout and the simple lint findings; build again after it
make -j2 build test   # both at once; two separate `make` commands would clash over the project file
```

## Where things go

- `Config/App.xcconfig`: the display name and the bundle ID. The other IDs and the App Group derive from it.
- `project.yml`: targets and build settings. The `.xcodeproj` is generated: never edit or commit it.
- `Packages/ParcFermeKit`: code shared by the app and the widgets, with its tests. It must also build for macOS, so that
  `make test-kit` works, and for watchOS.
- `design`: original artwork at full quality, not built into the app. `design/CATALOGUE.md` shows what there is. To skip
  downloading it, clone with `--filter=blob:none --sparse`, then run
  `git sparse-checkout set --no-cone '/*' '!/design/'`.
- Themes: colours and names in `Theme.swift` in the package; the icons and the Lime cars are made by
  `design/recolor.py`, never by hand. `CarImage.swift` repaints the cars for the other themes.
- Notifications and alarms: `Reminders` in the package decides what is pending, and `App/Reminders` passes it to iOS.
  Change the rules only in `ReminderPlan`.
- Great races of other series: `big-races.json` in the package's resources. Once a year, replace it with the next
  year's. Read each date and time on the organiser's own page and write it as it stands there, with that page and the
  day you read it. Leave out what you cannot confirm: a wrong date is worse than none. `BigRace` refuses an entry that
  is incomplete or cannot be right, and a test refuses one in the week of a Grand Prix. Never change a race's name
  within its year: a reminder that somebody asked for belongs to that name.
- `App`, `Widgets`: the iPhone's targets. `Watch`, `WatchWidgets`: the watch app and its complications, which the iPhone
  app carries. `AppTests`: checks of the built bundles only.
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
- All design is original: no Formula 1 logos, fonts or artwork, and nothing copied from another app. Describe features
  on their own merits, never against another product.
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
- Before opening it, run `make lint` and `make -j2 build test`. Say in it what changed, what you checked and what you
  could not.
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
