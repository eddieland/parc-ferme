# Art catalogue

Pictures the app can use, all in the style of the app icon. The app uses the sheet countdown. The uses named for the
others are suggestions.

- **These are originals.** Make smaller copies for the app from them, and leave them as they are.
- **Use them for headings, empty screens and prompts.** Buttons, tab bars and Lock Screen widgets should use SF Symbols,
  which take on the system's tint and stay clear when small.
- **They are drawn in Lime** on a transparent background. For another theme, recolour only the lime parts. The method is
  in [`recolor.py`](recolor.py), and in `CarImage.swift` in the package, which repaints the sheet countdown. It has not
  been tried on the other files.
- They were made with an image model, so they may not be protected by copyright.

## Objects

In [`objects`](objects). They read well from 44 points up. At 28 points only the simplest do, such as the trophy and the
bell. Most are 340 to 420 pixels wide, enough for about 110 points on an iPhone.

|  |  |  |  |  |  |
| :---: | :---: | :---: | :---: | :---: | :---: |
| <img src="objects/trophy.png" width="96" alt="Trophy"><br>**Trophy**<br>Winner, results<br>`trophy` | <img src="objects/podium.png" width="96" alt="Podium"><br>**Podium**<br>Standings<br>`podium` | <img src="objects/helmet.png" width="96" alt="Helmet"><br>**Helmet**<br>Drivers<br>`helmet` | <img src="objects/chequered-flag.png" width="96" alt="Chequered flag"><br>**Chequered flag**<br>Race<br>`chequered-flag` | <img src="objects/stopwatch.png" width="96" alt="Stopwatch"><br>**Stopwatch**<br>Qualifying<br>`stopwatch` | <img src="objects/start-lights.png" width="96" alt="Start lights"><br>**Start lights**<br>Session starting<br>`start-lights` |
| <img src="objects/tyre.png" width="96" alt="Tyre"><br>**Tyre**<br>Practice<br>`tyre` | <img src="objects/steering-wheel.png" width="96" alt="Steering wheel"><br>**Steering wheel**<br>Favourite driver<br>`steering-wheel` | <img src="objects/tools.png" width="96" alt="Tools"><br>**Tools**<br>Settings, repairs<br>`tools` | <img src="objects/calendar.png" width="96" alt="Calendar"><br>**Calendar**<br>Season<br>`calendar` | <img src="objects/bell.png" width="96" alt="Bell"><br>**Bell**<br>Notifications<br>`bell` | <img src="objects/globe.png" width="96" alt="Globe"><br>**Globe**<br>Time zone<br>`globe` |
| <img src="objects/map-pin.png" width="96" alt="Map pin"><br>**Map pin**<br>Circuit<br>`map-pin` | <img src="objects/paint-pot.png" width="96" alt="Paint pot"><br>**Paint pot**<br>Themes<br>`paint-pot` | <img src="objects/folded-sheet.png" width="96" alt="Folded sheet"><br>**Folded sheet**<br>Season finished<br>`folded-sheet` | <img src="objects/rain-cloud.png" width="96" alt="Rain cloud"><br>**Rain cloud**<br>Weather<br>`rain-cloud` | <img src="objects/moon.png" width="96" alt="Moon and stars"><br>**Moon and stars**<br>Night race<br>`moon` | <img src="objects/traffic-cone.png" width="96" alt="Traffic cone"><br>**Traffic cone**<br>Something went wrong<br>`traffic-cone` |

On a dark background the tyre, steering wheel and start lights fade, and need a thin pale outline.

## Sheet countdown

In [`countdown`](countdown): the sheet comes off as race day gets closer. The package has smaller copies, made by
[`recolor.py`](recolor.py), and `CoverStage` picks one by the date. The pictures share one frame, so they are cropped
and scaled the same way and the car stays in place.

|  |  |  |  |  |
| :---: | :---: | :---: | :---: | :---: |
| <img src="countdown/1-covered.png" width="150" alt="Covered"><br>**Covered**<br>More than 21 days to go<br>`1-covered` | <img src="countdown/2-nose.png" width="150" alt="Nose showing"><br>**Nose showing**<br>From 21 days before<br>`2-nose` | <img src="countdown/3-halo.png" width="150" alt="Back to the halo"><br>**Back to the halo**<br>From 7 days before<br>`3-halo` | <img src="countdown/4-nearly-off.png" width="150" alt="Nearly off"><br>**Nearly off**<br>Race weekend<br>`4-nearly-off` | <img src="countdown/5-uncovered.png" width="150" alt="Uncovered"><br>**Uncovered**<br>Race day<br>`5-uncovered` |

The covered car's sheet is a slightly greyer white than the others, which `recolor.py` evens out in the copy. In
`4-nearly-off` the back of the car sits a little differently.

## Country flags

In [`flags`](flags/README.md): one blank cloth flag and the flat design of each country, which a script prints on it.
Like the sheet, the flags keep their own colours in every theme.

## Race settings

In [`race-settings`](race-settings): three samples of a setting for each race in the calendar. None shows a real place.

|  |  |  |
| :---: | :---: | :---: |
| <img src="race-settings/harbour.png" width="240" alt="Harbour"><br>**Harbour**<br>By the sea<br>`harbour` | <img src="race-settings/desert-dusk.png" width="240" alt="Desert at dusk"><br>**Desert at dusk**<br>Desert, evening<br>`desert-dusk` | <img src="race-settings/forest.png" width="240" alt="Misty forest"><br>**Misty forest**<br>Hills and woods<br>`forest` |

The moss in the forest is close to lime, so mask it when recolouring.

## Scenes

In [`scenes`](scenes), with notes in its [README](scenes/README.md).

|  |  |  |  |  |  |
| :---: | :---: | :---: | :---: | :---: | :---: |
| <img src="scenes/off-season.png" width="120" alt="Off-season"><br>**Off-season**<br>No races yet<br>`off-season` | <img src="scenes/no-connection.png" width="120" alt="No connection"><br>**No connection**<br>Offline<br>`no-connection` | <img src="scenes/season-finished.png" width="120" alt="Season finished"><br>**Season finished**<br>After the last race<br>`season-finished` | <img src="scenes/race-day.png" width="120" alt="Race day"><br>**Race day**<br>The day itself<br>`race-day` | <img src="scenes/rain-delay.png" width="120" alt="Rain delay"><br>**Rain delay**<br>A delayed session<br>`rain-delay` | <img src="scenes/night-race.png" width="120" alt="Night race"><br>**Night race**<br>After dark<br>`night-race` |
