# Plan

An iPhone app that shows the Formula 1 season calendar, the next session with a live countdown, and the standings,
mostly as Home Screen and Lock Screen widgets. In weeks without a Grand Prix it counts down to a great race of another
series. It is for its owner's own use; an App Store launch is possible but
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
| 3 | The next-session widget | Done |
| 4, part 1 | The whole weekend in the large next-session widget, and the season calendar widget | Done |
| 4, part 2 | The app: a race with all its sessions, the night before, and races that are over | Done |
| 5 | The standings widget, and a standings screen in the app | Done |
| 6, part 1 | Local notifications before sessions, and the settings screen | Done |
| 6, part 2 | Alarms for sessions outside waking hours | Done |
| 7 | Apple Watch: complications and a small app | Done |
| Look, part 1 | Colour themes in the shared package | Done |
| Look, part 2 | The app icon in each theme, the theme picker and a themed widget | Done |
| Look, part 3 | The car's sheet comes off as race day gets closer: five stages in every theme | Done |
| Look, part 4 | A banner for each theme on the app's home screen | Done |
| Look, part 5 | Drawn country flags beside the race's name | Done |
| Look, part 6 | The app as a poster: its first screen, then a race, the big races and themes, and the rest | Done |
| Look, part 7 | A mark for every team, from one rule and a list | Done |
| The big ones, part 1 | The list of great races of other series, and the rule for who comes first | Done |
| The big ones, part 2 | They show in the next-session widget and on the watch, with a switch in the settings | Done |
| The big ones, part 3 | A row in the app, a screen for each big race with the organiser's page, and the whole list | Done |
| The big ones, part 4 | A notification or an alarm for a big race, for whoever asks | Done |
| The result under the sheet | No result shows until the person lifts its cover, on the iPhone and the watch | Done |
| Follow WEC, step 1 | A switch that brings the nine races of the World Endurance Championship | Done |
| Follow WEC, step 2 | Its season on a screen of its own, and cancelled races | Done |
| Follow WEC, step 3 | A quiet row below the poster in a shared week, and reminders for Grands Prix stay first | Done |
| Follow WEC, step 4 | Its calendar on the first screen | Done |
| 24-hour races | A notification or an alarm at each of four key times | Implemented |
| A question before a great race | One reminder suggestion on the first screen, and an optional notification | Implemented |
| Checks | A strict compiler, SwiftLint, and one `make lint` for every file | Done |

## The next pull requests

**Nothing new is planned until after the fourth race of the season, on 11 April 2027.** The app is ready for the season,
and four race weekends will show what is worth doing next. Until then only what is broken or wrong is repaired.

The owner's last picks, 2026-12-24, are all done:

1. **The big ones.** In weeks without a Grand Prix, the widgets, the watch and the app count down to a few great races
   of other series, so that the winter and August are not empty. A Grand Prix always comes first.
2. **The start has moved.** When a session gets another start time, the app says so. In parts: the history of the
   starts, with more requests in a race week; the old time struck through; saying it once; the widget keeps the alarms
   right; a start of one's own.
3. **The result under the sheet.** Whoever has not watched a race yet does not learn its result from this app.

**An exception to the pause was to follow the World Endurance Championship (WEC),** which the owner wants before its
first race, in Qatar on 27 March 2027. It is option B of [docs/more-series.md](docs/more-series.md), in the three steps
there. The look of steps 2 and 3 is that of the two drawings in it, made from the poster's own parts.

**A question before a great race is the other exception,** asked for by the owner's coordinator.

## Rules for all of them

- Countdowns use system-updating date text, not frequent timeline reloads.
- The app itself stays minimal: a season list, a race, the standings, settings, and widget previews.
- Times are stored in UTC and shown in the device's time zone.
- Unpublished session times are marked TBC and never guessed.
- A pull request that changes the look carries a before and an after, and four pictures at most.
- Design is original. `AGENTS.md` says what may be drawn for a team, a driver, a sponsor or a series.

**Out of scope:** live timing, Live Activities, news, accounts, Android.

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
- **Shape of `2026/driverstandings/?limit=100` and `2026/constructorstandings/`:** 25 drivers and 11 teams, as after
  the last round. Before a season's first result `total` is "0", `round` is null and the list is empty. Equal points
  still get different positions. A driver's `Constructors` are all teams of the season, in the order of the first race
  for each, so the last one is not always the current team: Lawson drove for RB, Red Bull and RB again, and the list
  says RB, Red Bull. Not known: what `round` says between a Sprint and its race.
- **`date` and `time` are in UTC**, so the Las Vegas race has Sunday's date. What `date` means when `time` is missing is
  not documented.

## Decisions

From PR 1 and the themes step, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** SwiftUI and WidgetKit, iOS 26 or later, no backend, no analytics, no third-party runtime dependency
  without a strong reason, XcodeGen with the project file not committed, and data shared through an App Group.
- **iPhone only, and in portrait only** (2026-12-25). The app used to turn with the phone, but no screen was designed
  for landscape, and the owner found that view of little use. That it is switched off, and not designed anew, is a
  default. The widgets and StandBy do not depend on this. By
  [Apple's talk](https://developer.apple.com/videos/play/tech-talks/111461/), the inner display of a folding iPhone does
  not honor the setting. So a screen can still be wide, and the theme screen keeps its limit of 640 points.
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
- **The next-session widget keeps the kind `NextSession`.** iOS matches widgets already on a Home Screen by it, so it
  never changes.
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
  the first day of the weekend, and uncovered on race day, until the race has ended. Then the sheet goes back on for the
  next one.
- **A repainted car takes about 5 ms**, measured on a Mac, and the last few are kept in memory: five in the widget, and
  one for each theme in the app, whose theme screen shows them all.

From centering the car, 2026-12-23.

- **Asked for: the car is centred by what the eye sees.** `CoverStage.middle` says where the drawn car's middle is in
  each picture, without the shadow, and `ThemeCar` puts that in the middle of its frame. So the car is a few points
  elsewhere from one stage to the next, and always in the middle.
- **The card draws the disc, not the background,** in `CarOnDisc`: one view for both keeps them together at any size. In
  medium and large the whole car is on it, with 8 points to the edges beside it. The small widget has no room for that:
  there the disc rises from the corner behind the car. The car is a little smaller in large, and in medium on a small
  iPhone.

From the poster (Look, part 6), 2026-12-24. It took the place of the banner of part 4.

- **Asked for: a bolder look for the app's own screens,** which were system lists with only a tint. The owner chose this
  from three working versions: a poster, on which the days to the race are the picture, all of it on the theme's field.
  It adds nothing to do. The widgets and the watch stay as they were.
- **It is still a `List` in a `NavigationStack`,** with `posterScreen()` and `posterRow(_:)` from `PosterScreen.swift`.
  So large text, VoiceOver and the bar's glass come from the system.
- **No text lies on a pattern.** The pattern is printed on a disc behind the car, in the colour of the theme's icon
  ground, and `PosterTests` compares the letters with the pixels behind them. Everything else is on the plain field.
- **In dark mode the three light themes swap their field and their text** (`Theme.onScreen(in:)`), so that no screen is
  bright at night. The nine others have a dark field already, and look the same in both.
- **The town is the large word,** because "British" or "Portuguese" says little alone. The race's name is beside it.
- **The poster counts calendar days where the viewer is,** and changes at midnight, when a session starts or usually
  ends, and when the app comes back to the front. Which race, and how far the sheet is off, come from `SessionOutlook`,
  so it agrees with the widgets. A race that is not confirmed gets no number. A tap opens the race.
- **The race on the poster is not in the list below,** so what its row would say stands under the poster: the weekend's
  dates, "Sprint", the night, the viewer's own time and the note.
- **A coming race's row has the day of the race, and not those of the whole weekend,** which are on its screen and in
  what VoiceOver says. Its country is only the flag. At accessibility text sizes, which have neither the tall figures
  nor a flag, the row says the dates and the country in words.
- **Asked for: the month stands above the day at the left of a row,** half as high (`PosterDate`, 2026-12-25). It used
  to be in the small line beside it, where it was easy to miss. The day got a little smaller for it, and no row got
  taller. The text beside it does not repeat the date: a big race has the weekday and the time, or "TBC"
  (`whenBesideDate`). Something that goes on for days keeps its dates there, because the last one is nowhere else. On a
  race's own screen, the days have their weekday above them and stay as they were.
- **The car may touch the edge of the number on a small iPhone,** and a test measures how much of it is hidden.
- **The standings are a button in the bar,** without the round that the old row showed. The standings say it themselves.
- **Each theme's line is the screen's title,** and its faint words are at the foot of the list. All of them are in
  `PosterWords.all`: a new theme needs an entry there.
- **At accessibility text sizes** the car, the disc and the tall figures of the days are left out.
- **On a race's screen one row is filled with the accent:** the session that is on, or else the next one. Its text is in
  the field's colour, at full strength. The days have tall figures, like the season's rows.
- **The car on a race's screen follows the widgets only for the race that is next.** Before that it is covered, and
  after it has no sheet. For a race that is cancelled or not confirmed it is always covered.
- **Where only the accent would mark a button or a link, it has an outline or a line under it too:** in Tangerine the
  accent is the colour of the text.
- **A big race's screen has its town as the large word,** but no car: that is not the car of its series.
- **The theme screen has the theme's name as the large word,** so a tap changes the whole screen at once.
- **The settings and the alarms are rows on the field too,** with a heading and a note where a form has a section's
  header and footer. Panels for them were tried and dropped: they hardly show on the palest and the darkest fields.
- **In the standings the leader's row is filled with the accent,** and the positions and points are in the poster's
  type. A covered result is the covered car on its disc, with the one filled button.
- **Two of the system's parts are not used on a poster,** because they bring colours of their own: the segmented picker,
  whose text had less than 4.5:1 in Red Hot and Loaded, and the picker that pushes a list, which came in black on white.
  `ChampionshipPicker` and `LeadPicker` take their place.
- **A sheet gets the theme's accent on its `NavigationStack`,** and its bar's buttons have no glass: it can be brighter
  than the field, and the accent hard to read on it.
- **A new screen that is not a poster yet** gets the system's look and the theme's tint, from the `NavigationStack`.

From the flags (Look, part 5), 2026-12-23.

- **Asked for: a drawn flag instead of an emoji.** It says where the race is held, so it follows the circuit's country.
  It stands right after the first line of the next-session card, the next race in the calendar, and the poster and the
  coming races in the app, there at the right edge, or under the town on the screen of a race or a big race. In small
  and medium that line is the session's name: beside the longer races' names there is no room.
- **The text never gives way:** without room for both at full size there is no flag, such as beside "Sprint Qualifying"
  in small. The calendar's other rows have none: a column of flags drew the eye away from the next race.
- **No flag without its colours,** so none on tinted and clear Home Screens: Italy, France and Belgium look alike there.

From the team marks (Look, part 7), 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for: one rule for every mark,** so that a team is a line in a list and never a drawing. Chosen from three
  ideas: the code on a small plate in the team's colour, with a pattern at the front. The others were a square with a
  pattern and no letters, and a code with a coloured line under it.
- **The letters are black or white,** whichever has more contrast: one of them has at least 4.5:1 on every colour.
- **Grey means that no colour is known.** A team without a line in the list gets its code from its name and its pattern
  from its ID, always the same. So a colour always means that somebody looked it up.
- **Left grey on purpose:** the sources do not agree on Brabham-Repco and BRM. Tobacco sponsors gave most of the colours
  of Team Lotus from 1970, McLaren from 1974 to 2005, Williams in the 1990s and others. A team keeps its pattern in the
  seasons without a colour.
- **Cooper-Climax is still grey,** though both sources say green for the works team: the owner has not decided on it
  yet. One line would change that.
- **Asked for:** Alpine stays pink and Mercedes teal, though they are sponsors' colours too.
- **The sources name a colour in words,** and the shade is ours. Both are lists in Wikipedia that ask for more
  citations.
- **A row shows the season's own marks:** the same team can look different in an old season.
- **Where it stands:** before the name of a constructor, and in place of the name in the small widget and on the watch,
  which have no room for both. After a driver's name in the widget, in place of the team's name. The small drivers'
  widget has room only for the front of the plate, without letters, and leaves it out where there are no colours.
- **Not on the Lock Screen or in a complication:** two rows of text fill those.
- **The tests know every team since 1950,** from Jolpica: only IDs, names and seasons, under Jolpica's licence.

From PR 4, part 2, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** the poster stands for the next race on top of the list, so there is no second countdown.
- **While a session is on, the poster says so** in place of the race's date, in the widgets' words.
- **The list starts with the race that is next.** Races that are over have a section of their own below, the latest
  first, with only a name and dates. So the list opens at now without scrolling by itself.
- **One rule for the night:** `nightName` gives "Saturday night" for a time before 5 AM. `nightText` uses it, and so do
  the list and the race's screen, which show the time already.
- **The track's own time** has the weekday only when it is another day there. It is left out when the clocks there show
  the same time, and when the venue's time zone is not known.
- **A race's sessions stand under their local days.** What is under way or next says so in words, and the first of
  the two is filled with the accent. The tall figures leave the month to the line on top.
- **A tap on a widget opens the race's own screen.** It used to highlight the race in the list.

From PR 4, part 1, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for: the weekend is the large size of the next-session widget,** not a widget of its own. A larger size adds
  detail for the same purpose, and a widget that is already on a Home Screen can simply be resized.
- **Asked for: a design made for reading at a glance.** Five rows share the height, with 20 pt type at the default text
  size. The day stands once, at the left of its first session. The session under way or next is a filled row, and the
  one after a session under way has an outline. The pull request has the layouts that were dropped.
- **A race that is not confirmed has no filled row,** and none of its sessions counts as over.
- **Asked for: a text effect.** Text that can touch a pattern has a soft shadow in a shade of the field
  (`liftedOffPattern`). An outline made small letters thick, and a panel had nothing left to do once the pattern ended
  above the rows. The shadow is off where the system removes the background.
- **Contrast is measured on the drawn widget:** `CardContrastTests` compares the letters with the pixels behind them, in
  every theme and size, without the shadow.
- **The calendar has no pattern,** because text covers all of it. The next race is a filled block at the top, then as
  many races as fit: 3 or 4 in medium and 8 to 11 in large at the default text size. A cancelled race stays in it,
  struck through, until its last session would have started. It lists only the running season.
- **Very large text** makes the header larger, but the five rows only as large as "Sprint Qualifying" and its time fit
  on one line. The calendar stops at the second accessibility size, and in medium before the first.
- **One timeline provider for every widget of the calendar's data,** `OutlookProvider`.
- **`.claude/skills/native-design`** has the design rules and a checklist, from Apple's published guidelines. It is the
  only part of `.claude` that git does not ignore.

From PR 3, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **The sheet is the countdown.** The small and medium widgets show the stage of the sheet. Beside a card with the same
  half-covered car every day, it says "far away" or "today" before anything is read, and the widget is a little
  different each week. The pull request has pictures of both.
- **The car is fully covered** for a race that is not confirmed.
- **How it counts:** days until the day before, hours and minutes on the day before, and seconds on the day itself. Days
  are the viewer's calendar days, not blocks of 24 hours. The system draws all three.
- **A timeline entry only where something changes:** a session's start or usual end, the midnights at which "Tomorrow"
  or "Today" appears, and the days on which the sheet moves. At most 20 entries, which covers a race weekend from a week
  before it.
- **A session is "Under way" for its usual length,** because no source publishes an end: 1 hour for practice and
  qualifying, 45 minutes for Sprint and Sprint Qualifying, 2 hours for the race, or until the next session starts. The
  app's list agrees with it.
- **Without a time there is no countdown in hours.** The widget counts days to the date, then says "Time TBC". A race
  that is not confirmed gets no countdown at all.
- **The widget fetches by itself,** within the same limit as the app. A time can change in the week of a race, and a
  widget that needs its app to be opened would then be wrong exactly when it matters. A file lock around the note of the
  last attempt keeps the app and the widgets to one request between them. The lock is never held during a request: iOS
  ends an app that is suspended while it holds one. An app that wakes up with an old answer does not overwrite what the
  widget has saved since. The widget waits 8 seconds for each answer, and asks iOS for a new timeline when the calendar
  is due again.
- **The Lock Screen shapes use fixed text sizes,** because their space is fixed. Very large text on the Home Screen
  leaves out the car and the town.
- **On a square widget the pattern fades higher up,** so that the date line stays readable over it.
- **How to add the widget** is one line above the list, shown only while no widget is installed.
- **Asked for: an Apple Watch app at the end.** The Lock Screen views use only what watchOS also has, the shared package
  builds for watchOS, and CI checked that until the iPhone app carried a watch app.

From PR 5, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for:** one widget for both tables, with a favourite whose row always shows, the last season's final standings
  until the new season has a result, clearly labelled, and a simple screen in the app.
- **In the widget gallery,** before the first fetch, invented names and points, on both devices: the API's data is not
  part of the app. Everywhere else it says "Nothing fetched yet".
- **When it asks:** an hour after the usual end of a race or a Sprint, then every 3 hours on the first day and every 12
  until the result is there, for 4 days. Two days after the session it looks once more, for a correction, and after the
  race of a Sprint weekend also after 12 hours. Without any result of the season it goes on every 12 hours. At no other
  time, so not at all in the winter. Both subjects share the file lock and a `Retry-After`; each has its own note of the
  last attempt.
- **The two tables are saved together,** and only if they are from the same round.
- **"2026 final" or "2027, round 5"** is on every widget and on the screen. A season is final once its last race's
  result is in, or the API was asked 4 days after the race and still did not have it. The new season takes over with its
  first result, which in 2027 is a Sprint.
- **A favourite further down takes the last row,** below a line. One without a result this season gets a row with
  dashes, so the choice is never silently dropped.
- **"None" is a choice of its own,** because iOS has no way to clear one.
- **All teams of a driver are shown,** because the API does not say which is the current one.
- **Every team has a mark:** see "From the team marks" above.
- **No pattern under the table,** because text covers the whole widget: only the theme's field.
- **Made for reading at a glance:** the rows are at body size and share the height, and nothing is under 13 pt at the
  default text size. At that size 4 or 5 rows fit in small and medium, and 11 to 14 in large. Without room for all, the
  gap goes first, then the mark, and never the name or the points.
- **A place too narrow for a name** has the team's code, which is the one on its mark.
- **One Lock Screen shape,** the wide one: the leader, and the second or the favourite. The others have no room for a
  table that can be read.
- **On iOS 26 this widget ignores its settings.** Built with Xcode 27.3 and run on iOS 26.5, a setting that is an
  `AppEnum` or an `AppEntity` always arrives as its default, though iOS saves and shows the choice. A `Bool` arrives. On
  iOS 27.2 all of them do. iOS 26 no longer matters (asked for), so there is no workaround.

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
- **How often it asks:** see the start that has moved. After a failure it waits as long as after an answer, but 6 hours
  at most, or longer if `Retry-After` says so, up to a week. A refusal without it counts as one hour. After no answer at
  all, as on a weak signal, it waits 15 minutes, so that a widget's failure does not hold up the app. Being offline does
  not count. The time is on disk, so launches do not add requests.
- **The cache keeps the API's answer as it came**, in the App Group, and the published calendar is added when it is
  read. A new version of the app can so correct its own calendar. A damaged file counts as no file.
- **After the last race** the finished season stays on screen until the next one is known.
- **Dates in the list are the viewer's**, except for a session without a time, which has the date at the venue.

From the start that has moved, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for:** the old start and the moment of the change are kept, only sessions of the next seven days are
  announced, the calendar in the app gives way to the API's without a crowd of changes, and the API is asked more often
  in a race week.
- **A move is found by comparing** the season as it was shown with the season after an answer, race by race. It is saved
  with the season, for a week. The time of a move is when this device got the answer: the API does not say when it
  changed something. A session that moves to another day without a time counts too.
- **The first time of a session is not a move,** unless it is on another day or the session had a time in the last week.
- **When the API's list takes over from the calendar in the app,** at once or in steps, only a difference in the next
  seven days counts. Two sources that disagree about July is not news, but tomorrow's start is, whoever was wrong.
- **A time that the API takes back is unknown.** The published one, which it had replaced, does not come back.
- **A cancelled race is held after all** only when it is in the API's list again, not when the flag is gone.
- **How often it asks:** once a day, every 6 hours from a week before a session, every hour from a day before until a
  day after, and every 30 minutes from 3 hours before until an hour after the start. The day after counts because a late
  start is often published only then, and a race that could not be run is put off to the next morning. A session without
  a time counts from the beginning to the end of its day. Whoever opens the app in those two days gets a new answer if
  the last one is 10 minutes old. That is about 30 requests on a day of a race weekend, and iOS gives a widget 40 to 70
  reloads a day. iOS can always make a widget wait longer, and it decides alone when the app may run in the background.
- **A cancelled race still counts for this,** because the source can be wrong or change its mind. Which races are
  cancelled is one more request: when a race goes missing, each time while a near one is not confirmed, and otherwise
  twice a day.
- **The API is asked for the next season** from a day after the last session, which can be late too.
- **Asked for: the old time is struck through beside the new one for a while.** That is a week from the moment this
  device noticed the latest move, at most until the session starts. It has its day too if that was another one, and its
  date if that was a week or more away, because the weekday could be the same. After two moves it is the latest time
  that no longer holds. VoiceOver says "moved from". It is in the Home Screen widgets, the wide Lock Screen shape and
  complication, the watch app and the app's race screen. The round, corner and one-line shapes have no room for it.
- **The new time always has its place,** and no text gets smaller than 11 points on the iPhone for the old one. Without
  room the day gets shorter first: "Fri" for "Tomorrow". Then only what is different stays of the old start, its time or
  its day, and then nothing. A weekday alone stands only where the days are counted or for one of the next six days. A
  test draws the longest cases in every card, on the smallest iPhone and watch.
- **Asked for: when the time was last checked, on the day of the session.** It has a line of its own in the widgets and
  in the watch app. In the medium widget it takes the place of the town, and in the small one too if there is no room
  for the line, with a tick for the word "Checked" if need be. If the name leaves no room for that, as about every
  second one on the smallest iPhone, the car makes way that day. The app's race screen always has it. The Lock Screen
  shapes and the complications have no room.
- **Known limit:** "Checked" is about the calendar as a whole. If the API has only the date of a session and its time
  comes from the calendar in the app, that time was not confirmed by the check.
- **Asked for: the app says once what moved and by how much.** Only for a session that the person follows or wants an
  alarm for, and only if one of its times is in the next seven days. "Race starts 1 hour, 30 minutes earlier", and below
  it the new time and the old one. If the list in the app is on the screen it is a card there with OK, and otherwise a
  notification, if those are turned on. Never both: what the app has shown does not come as a notification too.
- **It goes by what the person knows,** not by each change. They know what a notification has told them once it has
  come, and what the app has shown them. Two moves before anyone heard of them are one, and a start that is back by then
  is not mentioned. Whoever saw the first one, also without OK, hears about the second one.
- **What did not come still counts as news:** a notification that iOS refused, or that was due while notifications were
  off for the app. If they are on again before the app runs, it cannot tell, and takes it for one that came. If the app
  is ended in the moment after iOS took a notification, it can come twice, never not at all.
- **Several changes are one notification,** and a cancelled race is one, not one for each session. It waits until the
  person gets up, unless a session would start before that.
- **If the session has an alarm, only the alarm's own word is given,** and says by how much too. It waits for the
  morning as well, unless the session has started already or is about to, or its race is cancelled and another session
  would start before that. If the session starts before the morning, the alarm that rings is the word. An alarm that the
  app has set by itself, for a start that nobody has heard of, is not mentioned: the news of the start is enough.
- **Known limit:** a race that was cancelled, and then only loses that flag without being in the list again, is "Not
  confirmed" in the calendar. That is not said in a notification.
- **Known limits of the same kind:** a session that is cancelled after its start, as in a long rain delay, is said only
  if another one of that weekend is still to come. A move that a version of the app before this one has said with an
  alarm can be said once more after the update.
- **A yes to an alarm is a yes to the start on the screen.** The person counts on that one from then on, also if it had
  moved there too far ahead for any news. An alarm that has rung counts in the same way.
- **Only the next seven days,** as asked for. So a race that was put off by weeks, which the app has said, and that
  moves again before it is near, is not said a second time. The calendar shows it.
- **Nothing promises that the app tells of every change.** It can only say what it has found.
- **Asked for: a start of one's own,** for when the source is wrong for hours. It takes the place of the official one
  when the calendar is read, so widgets, notification and alarm follow by themselves. The saved calendar stays the
  official one. It is kept in a file of its own with one entry for each session, in which later choices can have their
  place too.
- **It ends when the source publishes anything else for that session,** also if that is the same time as the person's,
  and also if the source goes back again later. The same calendar once more does not end it, nor does a race that is
  missing from the list without being cancelled. An older calendar, as the watch can have, ends nothing. What counts is
  the calendar that the person saw, not when they tapped: an answer can be on its way just then.
- **Then the app says it once,** and by how much the new start differs from the person's own: that is the one they count
  on. Nothing is said if both are the same, nor about what the person has just set themselves.
- **A notification or an alarm says that it is for the person's own time.** Without it, nobody could tell later whose
  time it was.
- **The API is asked around both starts,** as often as for any other session: it can still correct itself.
- **It is set where the session's time is:** a tap on the session in the race screen opens a wheel, and "Set" ends it.
  "Use the official time" is above the wheel, so the way back is as short. This goes until a day after the later of the
  two starts, because a late start is often not published for hours.
- **A pencil stands beside every time that is the person's own,** in the widgets, the complications and the lists. The
  app also says "Your time", and has the official one below it. VoiceOver says "your own time". Shapes that show only a
  countdown have no room for the pencil, and there only VoiceOver says it.
- **Known limit:** if the API withdraws a time, and the watch did not see that, the watch takes the time from the
  calendar in the app for a new one. A person's own start then ends on the watch alone, until the API has a time again.
- **If the file with the choices cannot be read,** as before the first unlock, nothing is planned. An alarm must not go
  back to the official time because of that.

From the result under the sheet, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for:** results are covered by default, with one switch to show them always. One tap lifts the cover of one
  race, and it stays lifted. Until then the standings are those from before that race, and say from which round. Each
  device covers by itself, and only the lifting travels between them. When in doubt, covered.
- **One gate.** `SeasonStore.standings` and `standingsChoices` are the only ways to the standings for the app, the
  widgets, the complications, the gallery, VoiceOver and the widgets' settings, and they give only what may show. The
  rules are in `ResultCover.swift`, and `ResultCoverTests` has a test for each way in which a result could leak.
- **A table gives away every race and Sprint that had begun when the API first gave it.** The start is the earlier one
  of the official one and the person's own. The table's round is not enough: the API can renumber the rounds, and does
  not say whether a Sprint or its race came last. It counts as well, for a race that starts within two days of the
  table: that one was moved forward, or the device's clock is wrong. The table's time is that of the answer, not of the
  request, because an app can be suspended in between.
- **In doubt means:** a calendar that is not known, a damaged file, an app that is new here or has just been updated,
  and a table whose round is higher than the number of races that had begun. Then this device does not know of a race,
  its clock is wrong, or the API still counts a race that was put off. Such a cover says only "The latest results", and
  can be lifted all the same. A round that was lifted once stays lifted, whatever happens to the calendar after it.
- **If the clock was changed,** a table from a time to come goes by its round, and a cover that was lifted then is there
  again.
- **A cover never lifts by itself after some time.** Only the season before this app's first one shows at once.
- **What was lifted is lifted until a moment,** the time of the table that showed it. A race that is held later than
  that, because it was put off or cancelled first, is covered again. A start that is corrected by minutes is not.
- **Older tables stay as long as they are needed,** in `earlier-standings-<year>.json`: the newest one whose results are
  all lifted, and every one after it. So somebody who is two races behind lifts one after the other. On a device that
  was not there in between, one tap lifts them together, and the button says how many they are.
- **The cover can be lifted once the session's usual length is over,** counted from its latest start. Before that,
  the result would come later, without a cover.
- **A second tap within a second does nothing,** because the next race's button then stands in the same place.
- **A widget does not lift a cover.** Its tap opens the app at the standings. A tap on a widget is too easily a mistake.
- **The sign is a crossed-out eye beside the round,** in the widgets and complications. It says that there is more, and
  nothing about what.
- **While everything is covered, the choices for a favourite are in alphabetical order,** because their order is the
  table's.
- **The switch is one device's own** and does not travel. While it is on, the iPhone tells the watch every result as
  lifted. Turned off again, it covers what was not lifted by hand, except results from before the last weekend.
- **Between iPhone and watch,** the message has only the results that were lifted, and the receiver only adds them. No
  message can cover anything, and none can bring standings. The iPhone sends all it knows; the watch only what was
  lifted on it.
- **Nothing else in the app knows a result:** not the notifications, the alarms, the race's own screen or the poster.
- **Known limit:** on a Sprint weekend, if the race is run hours earlier than the calendar says, and the standings are
  fetched before the calendar, its result counts as the Sprint's.
- **Still to be seen on a real iPhone and watch:** how soon the watch hears of a lifted cover, and the widgets after it.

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
- **A notification for a session comes at its normal time, also at night** (asked for).
  The iPhone's Focus keeps it quiet.
- **If the chosen moment has passed, the next shorter choice counts,** so a race that moves forward is still announced.
- **Never twice:** a session that was announced is not announced again, unless it has another start time.
- **A race that is not confirmed is announced, and says so.** A cancelled one and one without a time are not.
- **Refilling.** The usual choices need 58 for the whole 2027 season, so nothing is left out. With every session on it
  is 120, and 64 last more than four months. The app plans again each time it opens and in a background refresh, which
  it asks for whenever the calendar is due again, also while the iPhone is locked. That refresh asks the API and reloads
  the widget too. The last notification planned says that it is the last, at the end of the season too, because the next
  season may not be known.
- **What iOS holds counts, not only the app's own record.** They can differ if the app is ended at a bad moment or iOS
  refuses a change. Before the first unlock after a restart no file can be read, and then nothing is changed.
- **Damaged settings stop nothing.** What is pending stays until the person has read that the settings are reset.
- **The widgets plan too, since 2026-12-24.** A widget can know of a change hours before the app runs again. After its
  fetch it brings alarms and notifications in line with the new calendar, by the app's own rules and record.
- **Only one at a time.** Two processes that write one record at once could set something twice or not at all. So the
  app and the widgets take turns, through a file in the App Group. A turn ends by itself after ten seconds without a
  step, because iOS can suspend a process at any moment. Whoever has lost its turn stops before its next change, but
  the step that it was in still happens, and the next run corrects it. The calendar and the time are read in the turn,
  so an old one never replaces a new one.
- **What takes the place of an alarm is there before the alarm goes,** because iOS can end a widget at any moment.
- **The widget waits five seconds at most for all that,** and then shows the new start in any case.
- **A widget changes nothing unless it sees all that the app has planned.** Apple does not say what iOS lets a widget do
  with the app's notifications and alarms. In the simulator with iOS 26.5 it can list, set and cancel both, but iOS
  tells it that nobody was asked for permission yet, so it goes by what the app saw last. If a list is not complete, or
  if the app had nothing to plan, it leaves everything to the app. Also if iOS refuses the new alarm: an alarm at the
  old time is better than a notification at night.
- **What cannot be promised:** a change is known only after somebody has asked the API. iOS decides when a widget makes
  a new timeline and when the app gets a background refresh. Without a widget, a network or a refresh, a notification or
  an alarm does not know of a changed time, so an alarm for a race that moved can still ring at the old time. There is
  no server that could wake the app. A flight or a clock change does not matter to a session's notification or alarm:
  each comes at a fixed moment, and says how long, not what time. An offer or a word about a changed alarm does name
  times, and those stay on the old clock until the app runs again.
- **Known limit:** a moment that passes while notifications are off in iOS Settings counts as announced, because the app
  cannot tell it from one that came. Twice would be worse.
- **A Focus or the scheduled summary can hold a notification back,** and that is wanted. So there are no Time Sensitive
  notifications.
- **Background refresh cannot run in the simulator** (`BGTaskScheduler` refuses it). A debug build has a button for it
  in the settings, and one for a test notification. A release build has neither.

### Alarms

From part 2 of PR 6, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** an offer of a real alarm for a followed session outside waking hours, never set without a yes, for one
  session or for all like it this season; a choice of how long before; a list to change or remove them; a word when the
  app moves or removes one by itself; and no Live Activity.
- **A session has an alarm or a notification, never both** (asked for). Without an alarm, the notification comes at its
  normal time, also at night. Waking hours, 8 AM to 11 PM at first, only decide what the app offers an alarm for.
- **An alarm is for a session at night.** If the session moves to the day, or the person travels, it becomes a
  notification, and turns back if that changes. A yes stays valid when a race moves, or gets another name or circuit.
- **A yes to one session means that one,** so it also rings by day if notifications are off, and if its kind is not
  followed any more. A yes to all of a kind is only for the nights, and only while the kind is followed.
- **Offers** appear in the app in the week before the next race weekend, for that weekend only. With "Also ask on the
  evening before" on, which it is not at first, one notification for each night asks three hours before bedtime, or
  later if that has passed. Any other night of the season can have an alarm from the list in the settings.
- **The night is named by its evening:** a race at 1:00 AM on Sunday is "Saturday night, at 1:00 AM on Sunday". That
  counts until 5 AM.
- **A race that is not confirmed keeps its alarm,** because a wrong silence is worse than a wrong alarm. The app and the
  alarm both say that it is not confirmed.
- **If iOS refuses an alarm,** because alarms are off for the app or there are too many, a notification comes at the
  alarm's time instead, and says that the alarm could not be set. The app says why.
- **Changes are told** in the app until they are dismissed, or for a week after the session. If the app was closed, a
  notification tells them too, in waking hours, if notifications are allowed. A yes to an alarm does not ask for that
  permission, because it is asked only when someone turns on notifications or the evening question, or asks for a
  notification for a big race. The settings say so.
- **What happened is saved, not the sentence.** The text is written again in each run, so it never names an old time. If
  an alarm was removed and the reason changes, such as a race moved to the day that is then cancelled, that is told as a
  new change.
- **Each alarm's ID is made from what it is:** session, start, time and title. AlarmKit refuses an ID that it already
  has (tried), and cannot change an alarm. So nothing is set twice, a changed alarm is a new one, and whatever the plan
  does not know is cancelled. The new one is set before the old one goes.

What AlarmKit does, from Apple's documentation unless marked as tried:

- It needs `NSAlarmKitUsageDescription` and the person's permission, or every alarm fails.
  ([scheduling an alarm](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)) Tried:
  Xcode ignores the key as an `INFOPLIST_KEY_` build setting, so it is in `App/Info.plist` itself.
- Only a countdown needs a Live Activity in the widget extension. These alarms have none, so they also have no snooze.
- A fixed date is one moment in every time zone.
  ([schedule](https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum)) Tried: an alarm
  survived a restart and a change of time zone, and rang on time.
- There is a limit, `maximumLimitReached`, without a number. Tried: iOS 26.5 took 600.
- An alarm that rang and was stopped is gone from the system's list.
- Its title is saved as a plain string. Developers report that a localized one can be missing after a restart.
- The simulator rings on the Home Screen, where the Dynamic Island cuts the title off. So "Race in 15 minutes" comes
  first. It can also set an alarm from a notification while the app is closed.

### The Apple Watch

From the two PRs of step 7, 2026-12-23. Defaults, unless marked as asked for by the owner.

- **Asked for:** the next session as circular, corner, rectangular and inline, the standings as rectangular, a countdown
  that runs by itself, and a watch that works without the iPhone after the first sync. No settings on the watch, nothing
  that arrives twice, and no flags.
- **The watch fetches for itself,** with the same client, cache, schedule and limits, in the watch's own App Group. That
  is the simplest way, because there is no second code path, and the most reliable: a copy from the iPhone would be as
  old as the iPhone app's last run, and the system decides when it arrives. The price is as many requests again as the
  iPhone makes. Until the first fetch the calendar in the app shows.
- **The iPhone sends the theme and the favourites,** as the application context of WatchConnectivity, which keeps only
  the latest. The theme goes when it changes, and both when the app opens and in its background refresh.
- **It also sends the person's own starts, and when it last found a change in the calendar.** A watch whose calendar is
  older asks the API again at once. A refusal or a failure still holds it back. So a new start reaches
  the watch soon after the iPhone app knows of it. A change that only a widget on the iPhone has found is sent when the
  app runs next.
- **A favourite belongs to a widget,** and the app reads it from the installed ones. If they differ, the one that was
  sent last stays while a widget still has it.
- **When it arrives,** as tried in the simulator: at once with the watch app open or closed. If the watch app was only
  suspended, it is there at that app's next run.
- **Two standings complications,** drivers and constructors, because there is no setting to choose with.
- **Asked for, in the app:** three short screens and no more. They are pages, one below the other: the next session with
  the car, in the theme's colours, then the weekend and the standings as lists on black, with the theme's tint.
  In Always On the first page is light text on black as well, because a dimmed field still lights the whole screen.
- **Text on the watch has 12 points or more,** Apple's minimum there, at the usual text size and above. Words get
  shorter first. The corner complication and those of a big race can be smaller.
- **The standings show four rows** of each table, with the favourite, and open in full from there. A tap on a standings
  complication opens that table, and any other complication the next session.
- **The weekend has no track time.** The iPhone app has it.
- **The watch app needs no iPhone to run** (`WKRunsIndependentlyOfCompanionApp`), and an iPhone without a watch never
  notices it.
- **The icon** is the Lime car alone, in the middle, because the watch cuts it to a circle and nobody could read the
  name there. It does not follow the theme: watchOS has no other icons for an app.
- **The top of the Infograph face** also has the Grand Prix, along the dial. A big race has its name in the round shape
  itself.
- **The minimum is watchOS 26,** as in the package and as iOS has it, so that CI's Xcode 26.6 can build the iPhone app
  that carries it. No work is spent on it.
- **The Smart Stack may suggest the next session** from an hour before each session until its usual end, and at no other
  time. Only sessions with a published time count.
- **`make build` covers the watch too,** so `make build-watch` is gone.
- **Not seen yet on a real watch:** the largest size, whose measures are taken from Apple's guidelines, how promptly the
  system reloads, the Smart Stack, and how bright Always On is. Not in a simulator either: the icon, and the Grand Prix
  along the dial of Infograph.

For the reminders:

- **The alarms are already on the watch.** An iPhone alarm also rings on a paired Apple Watch
  ([WWDC25, session 230](https://developer.apple.com/videos/play/wwdc2025/230/)), and iOS mirrors notifications. A watch
  app must not add its own for the same session, or both would come.
- **AlarmKit is not on watchOS.** The watch app can show what is planned, but not set an alarm.
- **Only one process may plan at a time.** The iPhone app and its widgets take turns, and share
  `Reminders/record.json` in the App Group. A watch has
  its own App Group, so it needs a copy sent with WatchConnectivity, and should send a yes or no back the same way.
- **`ReminderPlan` has no part of iOS in it,** so a watch app can use the same types and texts, such as `nightText`.

From the big ones, part 1, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for: a type of its own, `BigRace`,** and not another entry in the season's races. Standings and confirmations
  count on that list, and a session there ends after two hours.
- **Asked for: every date and time comes from the organiser's own page,** and `big-races.json` keeps the page and the
  day it was read beside each entry. The time is the one on the clocks there, as printed, and the app
  works out the rest. The weekday is written beside the date, so that most slips fail; one of whole weeks does not.
- **Asked for: a Grand Prix always comes first in its week.** That is from Monday, where the viewer is, until the end of
  race day. A race that only starts in such a week is never counted down to, because the countdown would stop short, and
  one that is still running when that Monday begins gives way: far east of the venue, that takes the last hours from
  Le Mans. A cancelled Grand Prix has no week, and one that is not confirmed has.
- **Of two big races in one week the first leads,** until it is over: Indianapolis follows the Nürburgring on race day.
- **A race with only a day is shown until that day ends at the venue,** and is never said to be under way. Two of them
  are races of 12 and 24 hours: their hours count as soon as the start time is in the file.
- **In the list for 2027:** the 24 hours of Daytona, the Nürburgring, Le Mans and Spa, the 12 hours of Bathurst, the 500
  miles of Daytona and Indianapolis, the night race at Bristol in August, and pre-season testing, which the official
  calendar gives as 24 to 27 February.
- **Without a start time as of 2026-12-24:** Bathurst, Daytona 500, Indianapolis, Spa and Bristol. Bristol's page shows
  one, but the series says that its start times are still to come.
- **The day of Spa comes from two pages of its organiser:** the event is from 24 to 27 June, and another race there on
  26 June is before the start.
- **Left out:** the 12 hours of Sebring, the 1000 km of Suzuka, Petit Le Mans, the Bathurst 1000 and the last races of
  the endurance world championship are in weeks of a Grand Prix. The organiser's pages give two dates for the 6 hours of
  Road America. No race in autumn was found that is worth it and in a free week.

From the big ones, part 2, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **It is the next-session widget, and not another one.** Whoever has it gets the big races without doing anything. The
  season calendar and the standings stay as they are.
- **The car stays,** and its sheet still follows the Grand Prix.
- **Asked for: the Grand Prix as a small second line,** such as "Bahrain GP in 80 days". It counts to
  the race and not to the first practice, because it does not name a session. It is plain text, so the
  timeline has an entry at each midnight while a big race leads. The round, corner and inline shapes have no room for
  it. In the large widget it stands above the weekend's sessions, of which none is filled then.
- **Asked for: "Hour 9 of 24" while a long race runs,** with a timeline entry for each hour. A race over a distance only
  says that it is under way, because nobody knows when it ends, and testing says which day it is.
- **Without a start time the largest text is the day of the week,** from the day before. There is no "TBC" as for a
  session: the race is not the app's subject, and the day is what is known. The day is the one at the track, and the
  widgets say so where the viewer's clocks differ: half of a Sunday in Australia is still Saturday in New York. The Lock
  Screen and the complications have no room for that.
- **Asked for: one switch, on at first.** `BigRaceStore` keeps it in the App Group, and the iPhone sends it to the watch
  with the theme. An older app on the iPhone sends nothing, which means on.

From the big ones, part 3, 2026-12-24. Defaults.

- **One row on the home screen, only while a big race leads.** It is right below the poster, above any alarm news, and
  has the widget's words, without the date that stands at its left. The season's list stays Grands Prix only.
- **A screen for each race has the date, the start there and here, and the organiser's page,** with the day it was
  read, so that anybody can check a date. It has a clock of its own, because the home screen's follows only what
  comes first there.
- **The whole list is behind the switch in the settings,** also while it is off.
- **A widget opens what it shows.** The link is `big-race:?id=`, and the watch app opens its first page.

From the big ones, part 4, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **A reminder for a big race needs a choice.** The race's own screen offers No, Notification or Alarm. The app can
  suggest that choice for a great race, by the rules below. The switch for notifications before Grand Prix sessions,
  the rules for a whole season and the offers of a night alarm are for Grands Prix.
- **An alarm rings by day too,** because it was asked for this very race. For a session, the notification is enough
  while the person is awake.
- **Both come as long before the start as those for a session.** An alarm is in the list of alarms too, and can have its
  own time there.
- **Only a race with a known start time can have one.** When a later version of the app has the time, the choice is
  there.
- **A big race's notification does not say that it is the last one,** unless some are planned for the season too: it was
  asked for by itself.
- **The three choices are on the race's screen itself,** and on the first screen while the app asks. A pushed picker
  hung the app on a race's screen.
- **With the switch off, none comes,** and the app says nothing about it. The choices stay for when it is on again.
- **`ReminderPlan` still decides everything.** A big race goes in as a session with a reference of its own, so that the
  limit of 64, moved starts and refused alarms work as before.

From following WEC, step 1, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for: a switch, off at first, that brings the championship's nine races,** and no sessions, standings or
  results. Why, and what was left out, is in [docs/more-series.md](docs/more-series.md).
- **Asked for: following nothing keeps the original list of great races.** `FollowedSeriesTests` holds it: the
  list, what leads at every change in 2027, and the reminders, against lines taken from the app before this step.
- **Asked for: a Grand Prix always leads its week.** The rule is the old one, so the week ends with race day where the
  viewer is. A race that is still running then leads until its end: in Paris, Austin's last two hours after midnight. On
  the west coast of America the race in Japan is on Saturday evening, and Imola has the Sunday.
- **The starts were copied by hand** from each race's own page on 2026-12-24, and all nine agree with the UTC time in
  the page's code, Le Mans too. The lengths in Austin (six hours) and Qatar (about ten) are not on those pages but on
  the organiser's [What is the WEC?](https://www.fiawec.com/en/page/le-wec-cest-quoi-1).
- **The names have no sponsors,** and Austin is "6 Hours at Austin" for the organiser's "Lone Star Le Mans".
- **The switch needs the one for all big races.** With that one off it is disabled, and keeps what was chosen.
- **Turning the series off is no news,** so its alarms go without a word. That of Le Mans stays: it is everybody's.
- **"SIL" and "SAO" in the round and corner shapes and in the inline one:** Silverstone and São Paulo have more than
  eight letters. Everywhere else the full word stands.
- **Upkeep:** a look at each race's page about two weeks before it, and a pull request only if something moved.

From following WEC, step 2, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for: the look of the drawing,** made from the rows of the poster's own season.
- **The season opens on the first screen,** from a row under its switch in the settings, and from each of its races.
  These ways are for whoever follows it.
- **The Grand Prix of the same weekend is found by the venues' days,** so it is the same one for everybody. In New
  Zealand, Austin starts on Monday morning, and is still on the weekend of the race in Spain.
- **The season is the year's list,** also with what is over. Once the next year's list is in, the old one is gone.
- **`cancelled` is written by hand,** in the entry of a race that will not be run. The entry stays, struck through,
  until the next list. An alarm for it goes with a word that says why, as for a Grand Prix. A notification only goes.
- **The app knows no result of another series.** The button goes to the organiser's page of results, and says so.

From following WEC, step 3, 2026-12-24. Defaults, unless marked as asked for by the owner.

- **Asked for: a quiet row below the poster** in the week of a Grand Prix, from Monday until that race is over. It has
  no countdown and no accent. Where the big race leads instead, once race day is over, it has the row that it always
  had.
- **Asked for: reminders for Grands Prix stay first** when more are planned than the 64 that iOS keeps.
- **Never at the price of a race that nobody hears of.** Whoever follows every session has more than 64 planned until
  the summer, so always giving way would lose Qatar. A race that only followers see gives way until four weeks before
  it. Its screen says so, and the first notification in those weeks asks to open the app, which plans it. Without one
  that can say so, it does not give way.
- **A race that everybody sees keeps its place in that queue,** as before.

From the WEC calendar on the first screen.

- **Asked for: Formula 1 and WEC above the season list,** with a tap or a sideways swipe to switch. This appears only
  while WEC is followed and great races are on. The settings row still opens the season on its own screen.
- **The next-race poster and its news are shared.** The switch comes below them and stays above the races as they
  scroll. It uses the theme's field and accent for contrast, like the standings switch. At large text sizes its
  labels can stack. VoiceOver says “World Endurance Championship” and identifies the selected season.
- **Home starts on Formula 1.** A widget opens its own destination and Back returns to the Home season that was open.
  Back from a race opened in the app does the same. Turning off WEC or great races takes Home back to Formula 1.
- **The shared poster keeps its position when it is in view.** When switching while reading the race rows, Home
  remembers the first visible row of each season and returns to it on the next switch from the schedule.

From the key times of a 24-hour race.

- **Each choice starts at No.** The race's screen offers a notification or an alarm at the start, 15 minutes before
  sunset, 30 minutes before sunrise, and with 15 minutes left. Each has its own choice. A race without a start time
  offers none. A time outside the race is left out.
- **Daylight is calculated offline** from the track coordinates in `big-races.json` and the track's calendar. The
  [US Naval Observatory's method](https://aa.usno.navy.mil/faq/sun_approx) uses a standard horizon. The screen says
  the time in the viewer's time zone and names the night by its evening, as for other reminders.
- **The choices follow changes to the start.** The reminders share the usual queue. A reminder at the same minute as
  another for that race is delivered once, with a ringing alarm first. A notification comes at its chosen time even
  at night. An alarm chosen for a key time also rings by day. Notices about moved alarms follow waking hours.

From the question before a great race. Defaults, unless marked as asked for by the owner's coordinator.

- **Asked for: one quiet card on the first screen.** From seven days of 24 hours before the start until it starts,
  the nearest race that can have a question comes first. With two starts at the same moment, the names give their order.
- **Asked for: when the race is already by the poster or in the row below it,** the question stands close under the
  race with no rule between them. VoiceOver names the race in the question and each choice. Otherwise the card
  stands under the news and gives the race's name, day and start on the viewer's clock.
- **Asked for: only great races with a start time.** Following WEC brings its whole calendar, and the races already on
  the great list can have the question. Cancelled races and testing have none. A correction moves the week with the
  start.
- **Asked for: a Grand Prix session has the day before and the time it is on.** The card and the notification both
  give way from 24 hours before a session until its usual end. A session with only a day keeps that day at the
  venue and the 24 hours before it. A cancelled Grand Prix does not keep any time. The question needs a Grand Prix
  calendar so that it can check.
- **Asked for: Alarm, Notification or No ends the question for that race.** The card and the race's `Remind me`
  choices are the same choice. One already given for a key time counts too. No is saved, also when there was no
  reminder before. An older No that left nothing saved cannot be known. A changed start keeps the choice, and a
  race of another year is another race. With no choice, the card can come back, and the next race can take its place
  when it goes.
- **The card asks iOS for no permission.** It saves the choice. Someone who has yet to allow it can do that on
  the race's screen. An alarm that iOS cannot set follows the usual rule for a notification in its place.
- **Asked for: two switches beside the one for great races.** The card is on at first, and the question as a
  notification is off. Either can be on by itself. Both give way to the switch for great races and keep what was
  chosen when it is off. The notification switch asks for no permission either.
- **Asked for: the question comes once by notification,** only if iOS already allows it, and a tap opens the race's
  screen. It has no sound. The plan takes the first waking time in the week, outside the hours that a Grand Prix
  keeps. When the app first plans it in that week, it leaves at least a minute to set it. It uses only spare places
  of the 64 after the rest of the plan, nearest race first. A card stays available until a choice, also if the
  question came by notification.
- **Once its time has passed, it counts as asked.** That includes a question whose setting was interrupted and which
  iOS no longer shows as pending. It uses the device's clock for waking hours. A change of zone or calendar needs a
  new plan for the start named in its text and the hours kept for a Grand Prix. Focus and scheduled summary can
  still hold it back.

## Open

- **The question before a great race.** The original card has been seen in the simulator in two themes and at all
  text sizes. Check the question under its race, including with VoiceOver, and the notification's delivery in waking
  hours and its tap into the race's screen.
- **Key times.** Check the menu and its date at large text sizes and with VoiceOver, and verify permission prompts
  and delivery for a key-time notification and alarm.
- **Asking the organiser of WEC.** Its terms, read strictly, do not allow even dates noted by hand. Before an App Store
  launch it has to be asked. The owner decides when.
- **Artwork.** [`design/CATALOGUE.md`](design/CATALOGUE.md) shows the pictures ready to use: small objects, scenes and
  sample race settings. The sheet countdown is in the package. Whether and where to use any of them is undecided.
- **Final name.** Change it in `Config/App.xcconfig`, and draw `design/icon-name.png` again, because the icon shows the
  name ([design/README.md](design/README.md)). A new bundle ID makes a new app, with an empty App Group, so settle that
  before the app holds anything worth keeping.
- **App Store launch.** Undecided, and tied to the API's non-commercial terms above. It would also need a privacy
  manifest that declares `UserDefaults`, and a decision on the icon, which may not be protected by copyright
  ([design/README.md](design/README.md)).
- **What only a phone can show.** The owner has run the app on an iPhone. Still to be seen there: that the app stays
  upright when the phone is turned, StandBy, travel to another time zone, how promptly iOS reloads the widgets, and
  whether they stay within its limits on memory and time. So are notifications and alarms, because the iOS 27.2
  simulator never answered about them: the question for permission, a notification and an alarm that arrive, the first
  tap on "Set alarm" (it showed nothing there), whether a widget may bring both in line with a new calendar while the
  app is closed, and whether "Turn on in iOS Settings" opens the right page. The countdown's colour and movement are in
  the notes for a new widget, and what a watch has to show is under "The Apple Watch".
- **The minimum is still iOS 26,** which no longer matters (asked for, 2026-12-24). Raising it to iOS 27 is a step of
  its own, because CI runs the tests on iOS 26.5.

## Seen by a new user

Someone who did not know the app used it for a race week in the simulator (2026-12-24). What got in the way most is
fixed. Still open, the most bothersome first:

- VoiceOver reads the pickers for the waking hours as "From" and "To", without saying of what.
- In a far time zone the app says "Sunday night" for a session after midnight, and the widgets do not.
- With notifications off, nothing says that the switches for the sessions still choose which ones can have an alarm.
- A session that is on is "Now" in one place and "Under way" in another.
- The wide standings shape, on the Lock Screen and the watch, drops the words "Drivers" and "Constructors" where they do
  not fit.
- In the largest text the large standings widget has no room for every team, and does not say that there are more.

## Notes for the watch app

- **The rules are in `.claude/skills/native-watch`,** and "Left to refine" there compares this app with Apple's
  guidance for watchOS 27.
- **What is on the screens is in the package,** in `WatchScreens.swift`, so that `WatchScreenTests` can draw it. `Watch`
  has only the lists around it, which a test cannot draw.
- **A title is on the right, below the clock,** and has room for "Emilia-Romagna GP".
- **To try a link,** tap a complication: `simctl openurl` cannot open one, because the app registers no scheme.
- **To see a state,** write a `season-<year>.json` as below in the watch app's App Group, and install the app again.

## Notes for the app's screens

- **`HomeView` stores the moment that its screens show** and passes it down. Do not read `.now` in the body of a
  `TimelineView` that has another one inside: each pass gives the inner one a new schedule, which starts the next pass,
  and the app hangs on a white screen.
- **Fetching and the reminders start apart.** iOS can take long to answer about notifications, and in a clean iOS 27.2
  simulator it never does. What needs that answer must not hold up the rest.

## Notes for a new widget

- **`SessionOutlook` is the pattern to follow:** a plain value that says what to show at one moment and when that
  changes (`nextChange`), made by the store, with no view in it. The timeline is a list of them, and the tests need no
  widget. `SessionOutlookText.swift` turns it into text.
- **`SeasonStore.shared.season(at:)`** gives the season to show: this year's until its last race has ended, then the
  next one if it is known. `Race.isOver(at:)` is false while the race is under way.
- **Timeline provider:** use `OutlookProvider`, or do as it does. `SeasonUpdater.refreshCalendar()` comes first, and all
  widgets can share it: callers at the same moment share one request, and the file lock covers the app. Ask for the next
  timeline at the last change or at `nextFetch(after:)`, whichever is first.
- **Standings come only from `SeasonStore.standings` and `standingsChoices`.** They leave out what is covered. Never
  read a standings file or `standingsOnDevice` for something that a person can see, and add each new way of showing a
  result to `ResultCoverTests`.
- **The app already reloads every widget** when new data arrives or the theme changes, also new kinds.
- **Give `Text` the time zone through the environment.** `Text(date, format:)` ignores the one in its style. In a widget
  the device's own is already there.
- **A tap** opens the app at a race through `widgetURL(race.link)`; the medium and large widgets can use `Link` for each
  race. `HomeView` leaves any other screen and opens the race's own.
- **To see a state in a simulator,** write a `season-2026.json` with an invented race and a `last-attempt.json` with a
  long wait in the App Group's `Library/Application Support/Season`, then install the app again: that reloads the
  widgets. Boot the simulator with `SIMCTL_CHILD_TZ=Europe/London xcrun simctl boot <id>`, so that the Home Screen does
  not show your own time zone.
- **A countdown is painted** (`painted(_:)`), because the system sometimes drew it black. That was seen and fixed in the
  iOS 27.2 simulator only; whether an iPhone keeps the colour too is still to be seen.
- **Look at a moving countdown on a phone.** In the iOS 27.2 simulator every live text in a widget stands still while
  the page stays on screen, Apple's own timer too. The Lock Screen gives text styles other sizes than an app does, so
  look at the real thing there and do not trust a rendered picture.

## Notes for a widget's look

- Read the theme with `ThemeStore.shared.theme` when making a timeline entry, as `OutlookProvider` does.
- Use `ThemeBackground` in `containerBackground`, and `ThemeCar` where there is room; under a `NextSessionCard` pass
  `hasCar: true`, because the card draws the disc. On a square widget the pattern is
  at the bottom, so keep text at the top; on a wide one it is on the right, so keep text on the left.
- Put `theme.text` and `theme.accent` only on `theme.field`. Without a background (`@HasBackground` in the widgets:
  tinted and clear Home Screens, StandBy), use `.primary`. `showsWidgetContainerBackground` alone is not enough: it can
  be true on a clear Home Screen, where a filled shape then hides its text.
- The app's theme screen previews the widget with `NextSessionCard`, the same view the widget uses. Keep it that way.
