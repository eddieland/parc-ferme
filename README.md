# Parc Ferme

An iPhone app for the Formula 1 season: the calendar, a live countdown to the next session, and the standings, mostly as Home Screen and Lock Screen widgets. It is a personal project, and "Parc Ferme" is a working name.

**This app is unofficial. It is not associated with, endorsed by or sponsored by Formula 1, the FIA, or any team.** F1, FORMULA 1 and related marks belong to their owners.

It is at an early stage: today it is a plain app screen, one placeholder widget and a choice of colour themes. [PLAN.md](PLAN.md) has what comes next.

## Build it

You need a Mac with Xcode 26.6 or later, an iOS 26 or later simulator, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
make project
open ParcFerme.xcodeproj
```

Then choose the `ParcFerme` scheme and an iPhone simulator, and run. The Xcode project is generated from `project.yml` and is not committed.

To check it from the command line:

```sh
make test   # SIMULATOR='iPhone Air' picks another simulator
make lint
```

### On your own iPhone

Create `Config/Local.xcconfig`, which git ignores, with your own signing team:

```
DEVELOPMENT_TEAM = <your team ID>
// If your team cannot register the app's ID, use one of your own:
// APP_BUNDLE_ID = com.example.parcferme
```

Run `make project` again, choose your iPhone in Xcode, and run.

## License

The code is under the [MIT License](LICENSE).
