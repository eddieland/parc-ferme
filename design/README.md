# The icon and the themes

Parc fermé is where the cars are locked away overnight. So the icon is a car put to bed: a racing car under a plain
white sheet, pulled back as far as the halo. The app's name is painted on the ground beside it, like a road marking.

A theme changes the car's colour, the ground behind it, and the colours and pattern of the widgets.
**The sheet always stays white.** It is what the themes have in common, and what makes the car read as covered.

## The themes

Lime (the default), Ice, Red Hot, Charge, Tangerine, Runway, Blueberry, Workshop, Disco, Riptide, 💸 Loaded and Black
Tie.

- Themes are named for their look.
- Only Loaded has an emoji. VoiceOver reads just "Loaded".
- Lime is the default and the plainest: it has no pattern.
- The name on the icon is white, or navy where the ground is too light for white.

## Tried and dropped

Every draft is in [`drafts`](drafts/README.md).

- **A sheet with a face.** It read as a ghost.
- **A car seen from above, in a parking bay.** The covered car was the better idea.
- **A fitted cover in a colour.** It read as bodywork, not as a cover. A loose white sheet does not.

## The files

The icon has two layers, lossless: `icon-car.png`, the car on plain ground, and `icon-name.png`, a mask of the letters.
`recolor.py` makes each app icon in `App/Assets.xcassets` from them. **If the app's name changes,** only `icon-name.png`
has to be drawn again. The watch has the car alone, from [`countdown`](countdown), in `Watch/Assets.xcassets`. It also
makes the package's five cars, one for each stage of the sheet coming off, from [`countdown`](countdown). Those are only
in Lime: the package repaints them in the theme's colour when it draws them, with the same method. It needs
[uv](https://docs.astral.sh/uv/), which fetches the two Python packages it uses:

```sh
uv run design/recolor.py
```

To add a theme, add its colours to `Theme.swift` in the package, and its car and ground to `recolor.py` too, then run
the script and `make test`. The two files must match. Do not edit the made files by hand.

The country flags are made in the same way, by a script of their own: see [`flags`](flags/README.md).

## Where the picture came from

The car and the lettering were drawn with an image model from a written brief, then separated and recoloured in code.
Art made that way may not be protected by copyright, so others may be free to reuse it. If exclusive rights ever matter,
have a person redraw it.
