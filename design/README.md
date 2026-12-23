# The icon and the themes

Parc fermé is where the cars are locked away overnight. So the icon is a car put to bed: a racing car under a plain white sheet, pulled back as far as the halo.

A theme changes the car's colour, the ground behind it, and the colours and pattern of the widgets. **The sheet always stays white.** It is what the themes have in common, and what makes the car read as covered.

## The themes

Lime (the default), Ice, Red Hot, Charge, Tangerine, Runway, Blueberry, Workshop, Disco, Riptide, 💸 Loaded and Black Tie.

- Themes are named for their look.
- Only Loaded has an emoji. VoiceOver reads just "Loaded".
- Lime is the default and the plainest: it has no pattern.

## Tried and dropped

Every draft is in [`drafts`](drafts/README.md).

- **A sheet with a face.** It read as a ghost.
- **A car seen from above, in a parking bay.** The covered car was the better idea.
- **A fitted cover in a colour.** It read as bodywork, not as a cover. A loose white sheet does not.

## The files

`lime.png` is the master, lossless. `recolor.py` makes everything else from it: each app icon in `App/Assets.xcassets`, and each cut-out car in the shared package. It needs [uv](https://docs.astral.sh/uv/), which fetches the two Python packages it uses:

```sh
uv run design/recolor.py
```

To add a theme, add its colours to `recolor.py` and to `Theme.swift` in the package, then run the script and `make test`. Do not edit the made files by hand.

## Where the picture came from

The master was drawn with an image model from a written brief, then recoloured in code. Art made that way may not be protected by copyright, so others may be free to reuse it. If exclusive rights ever matter, have a person redraw it.
