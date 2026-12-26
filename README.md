# Parc Ferme

An iPhone app for the Formula 1 season: the calendar, a live countdown to the next session, and the standings, mostly as
Home Screen and Lock Screen widgets. It is a personal project, and "Parc Ferme" is a working name.

**This app is unofficial. It is not associated with, endorsed by or sponsored by Formula 1, the FIA, any other series or
race, or any team.** F1, FORMULA 1 and the names of races and series belong to their owners.

It is at an early stage. Today it has:

- **The next-session widget,** in small, medium, large and the three Lock Screen shapes: what is on next, where, a live
  countdown, and the start in your own time. Large adds every session of the weekend. The sheet comes off the car as
  race day gets closer.
- **The season calendar widget,** in medium and large: the coming races, their dates and the Sprint weekends.
- **The standings widget,** in small, medium, large and the wide Lock Screen shape: drivers or constructors, with a
  favourite that always shows. Its own settings need iOS 27.
- **No spoilers:** the result of a race or a Sprint stays under a cover, on the iPhone and the watch, until you lift it
  with one tap. Until then the standings are those from before it. A switch in the settings shows every result at once.
- **The season as a plain list,** and both championships, also offline.
- **Apple Watch complications:** the next session and its countdown as circular, corner, rectangular and inline, and
  both standings as rectangular.
- **A small Apple Watch app:** the next session with the car, its weekend and both championships. The watch fetches its
  own data, so it does not need the iPhone nearby.
- **The big ones:** in weeks without a Grand Prix, the next-session widget and the watch count down to a great race of
  another series, such as Le Mans, and say which hour it is in. The app has the whole list, with the organisers' pages.
  A Grand Prix always comes first, and a switch in the settings turns it off.
- **Follow the World Endurance Championship:** a second switch, off at first, brings all nine races of 2027. The free
  weeks then count down to three more of them, and each can have a reminder. Tap WEC above the season list or swipe
  sideways to see its calendar on the first screen. Its season also opens from settings and from its races.
  A race in the week of a Grand Prix has a small row below the poster.
- **Notifications before sessions,** for the kinds of session you choose, and before a big race if you ask for it.
- **Twelve colour themes** for the widgets and the icon.

[PLAN.md](PLAN.md) has what comes next.

## Build it

You need a Mac with Xcode 26.6 or later, its iOS and watchOS platforms (Xcode → Settings → Components), an iOS 26 or
later simulator, and [uv](https://docs.astral.sh/uv/) (`brew install uv`), which runs some of the lint. The other tools
install themselves.

```sh
make project
open ParcFerme.xcodeproj
```

Then choose the `ParcFerme` scheme and an iPhone simulator, and run. The Xcode project is generated from `project.yml`
and is not committed.

To check it from the command line:

```sh
make test   # SIMULATOR='iPhone Air' picks another simulator
make lint
```

### On your own iPhone

1. In Xcode, open Settings → Apple Accounts and sign in with your developer account.

2. Create `Config/Local.xcconfig`, which git ignores, with your team ID. It is under Membership details on
   [developer.apple.com/account](https://developer.apple.com/account).

   ```text
   DEVELOPMENT_TEAM = <your team ID>
   // If your team cannot register the app's ID, use one of your own:
   // APP_BUNDLE_ID = com.example.parcferme
   ```

3. Connect the iPhone with a cable, unlock it and tap Trust. If Xcode asks for it, turn on Settings → Privacy & Security
   → Developer Mode on the iPhone, which restarts it.

4. Run `make project`, open the project, choose your iPhone at the top of the window, and press Run. Xcode registers the
   app, the widget and their App Group with your team.

   The watch app is inside the iPhone app, so this builds it too. No watch is needed.

Then touch and hold the Home Screen, and tap Edit → Add Widget. The app stays on the phone without the Mac until its
signing expires, after a year with a paid account. Run it again to renew it.

### On your Apple Watch

Do this once, with the watch paired to that iPhone, unlocked and near it.

1. Run the app on the iPhone first, as above, and leave the iPhone connected.
2. In Xcode, choose the `ParcFermeWatch` scheme and then your watch at the top of the window. Xcode registers the watch,
   the watch app and its complications with your team.
3. If Xcode asks for it, turn on Settings → Privacy & Security → Developer Mode on the watch, which restarts it.
4. Press Run. The first time can take some minutes.
5. Open the app once on the iPhone, which sends your theme and favourites.
6. Touch and hold the watch face, tap Edit, swipe to the complications, and choose this app for a slot.

From then on, running the iPhone app brings the watch app along. If it does not, tap Install beside it in the Watch app
on the iPhone.

The favourites are those of the standings widgets on the iPhone, and the theme is the iPhone app's. A result that you
show on one of the two shows on the other as well, once they have reached each other.

## Data

- **Race data** comes from [Jolpica F1](https://github.com/jolpica/jolpica-f1), for non-commercial use under
  [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
- **The 2027 calendar in the app** has the dates and times that the FIA and Formula 1 published. The app uses it until
  the API has the season. [The file](Packages/ParcFermeKit/Sources/ParcFermeKit/Resources/season-2027.json) names its
  sources.

## License

The code is under the [MIT License](LICENSE), which does not cover the race data.
