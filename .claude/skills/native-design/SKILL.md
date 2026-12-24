---
name: native-design
description: >-
  How a widget or an app screen in this repository must look and read, from Apple's published guidelines, with a
  checklist to go through in the simulator. Use it before you add, change or review a widget, a watch complication, a
  SwiftUI screen, a theme or anything with Liquid Glass.
---

# Native design

The rules come from Apple's guidelines, linked below, and from what the owner asked for. The theme brings the colour and
the drawn car. Everything else should feel like part of iOS.

## Widgets

1. **One purpose per widget.** A larger size adds detail for the same purpose. It is never the smaller one stretched,
   and never a second widget that says the same.
2. **One thing is the largest.** Decide what a glance is for, and give it the largest type. Two things that shout cancel
   each other out.
3. **Fill the area.** Rows share the height evenly. If there is a gap at the bottom, the type is too small or the rows
   too few. If it feels full, leave something out before you shrink the type.
4. **Type.** Text styles only, so that it follows the viewer's text size. At the default size, table rows are at body
   size or larger in a large widget, and nothing is under footnote (13 pt). 11 pt is Apple's limit for any text, so keep
   `minimumScaleFactor` above what would pass it.
5. **Times and dates** have `monospacedDigit()` and line up at the right edge.
6. **Now is a filled row** in the theme's accent, with text in its field colour (`AccentFill`). What is over steps back
   with `Theme.quietOpacity`. Never say something with colour alone.
7. **Text never runs over a pattern** if the layout can avoid it. Keep patterns behind the car or fade them out before
   the rows. All text has 4.5:1 against the pixels behind it, in every theme: `CardContrastTests` draws and measures it.
   Where a letter can still touch a stripe, add `liftedOffPattern(of:)`. It does not replace the contrast.
8. **The car is in the middle** of its frame and of the disc behind it, by what is drawn, without the shadow:
   `CarPlaceTests` measures it. Use `ThemeCar`, or `CarOnDisc` in a corner, and no offsets of your own.
9. **A flag** stands right after a text, with `FlaggedText`: only if both fit, only in colour, and not in every row. The
   text's label is `Race.spokenName`, so that VoiceOver says the country once.
10. **Margins** are the system's. Only a filled row may reach into them, so that its text lines up with the rest.
11. **A tap** opens the app at what was tapped. Apple's limit for a target is 28 pt high. The rows of a medium widget
    may be 24 pt, because a wrong tap there only opens the row beside it.
12. **The gallery** gets one description for all sizes, which starts with a verb.

## Live text

A countdown that the system keeps up to date claims far more width in a widget than it needs, and a drawn preview does
not show that.

- Never measure it with `ViewThatFits`. Put a hidden plain copy in the layout and the live text over it, as
  `CalendarCard` does.
- Never give it `fixedSize()`: the system then stops drawing what comes after it.

## Clear, tinted and StandBy

The system takes the background away and puts glass or a tint there. That is where a widget gets Liquid Glass: do not
draw it yourself.

- Put the background in `containerBackground(for: .widget)`. Where `@HasBackground` is false, use `.primary`, and no
  theme colours, shadows or patterns. A drawn preview cannot show this: look at a real Home Screen.
- Mark the one or two things that matter most with `widgetAccentable()`.
- A filled shape turns into one flat colour, so its fill must be pale or its text disappears.
- Pictures need `widgetAccentedRenderingMode`.

## The watch

A glance lasts a second or two, so a complication says one thing: what is next, and how long until then.

1. **Every shape has its own view,** in `Complications.swift`. Only the wide one is shared with the Lock Screen. Round
   is 42 points on the smallest watch against 72 there, so it has two lines and a countdown in one unit. Wide is 150 by
   57.
2. **Live text and curves.** A face bends the corner's label, and the inline shape too on many faces. There,
   `Text(.currentDate, format:)` is not drawn, and it can take the whole label with it, without a warning. Use
   `curvedHeadline`: a `Text(timerInterval:)`, and for days a plain text with a timeline entry at each midnight. Live
   text does not bend as the corner's main content either, so the session's name goes there.
3. **Faces decide the colour.** On most, each complication may keep its own; others tint everything. Mark the countdown
   with `widgetAccentable()`, and use the theme only through `ComplicationColors`, which is nil on a tinted face.
4. **On a face there is no background;** the text is on black. In the Smart Stack the same view has the
   `containerBackground` behind it.
5. **Always On needs no code** here: with the wrist down, the system dims the text and shows `12:33:––` for a timer.
   Never fill a large area on a face.
6. **Tests measure the shapes** at the sizes of the smallest and the largest watch: `ComplicationTests`. They run on the
   Mac, which has no corner and no curves, so look at those two once on a real face if you change their text.
7. **To reload,** the system allows about 40 to 70 updates a day for a widget that is often seen. Live text costs none.
8. **The app is three pages,** one below the other, and the Digital Crown moves through them. Only the first has the
   theme's field and pattern. Lists stay on black with the system's rows, where the theme is only the tint: some fields
   are light, and the system's text is white. The clock too, so the first page sets `toolbarColorScheme` for them.

## The app

1. **Standard parts first:** `NavigationStack`, `List`, toolbars, sheets, system fonts and SF Symbols. They get Liquid
   Glass, large text, dark mode and VoiceOver without any work.
2. **Glass is for controls and navigation,** floating above the content. Never for the content itself, never glass on
   glass, and no backgrounds of our own on bars.
3. **System colours** for text and backgrounds. The theme is the tint, and the field of a card that shows the car.
4. **Targets** are at least 44 pt high.
5. **Section headers** are in sentence case, like the rest of the app, not in capitals.

## Checklist

**Tests check** contrast in every theme and size, where the car stands, and texts and dates. Trust them, and add to them
rather than looking at more pictures. Open one yourself only when a test cannot tell, or for a theme known to be hard:
Tangerine, Workshop, Loaded, and Charge with its disc.

**Look once,** in one theme on one iPhone, at real size and at arm's length:

- [ ] What do you read first? Is that what the widget is for?
- [ ] Is there empty space beside small text? Is any line too long for its width?
- [ ] If you changed a fill, a picture or a background: the clear or tinted Home Screen.
- [ ] If you changed a layout: the largest text size on the smallest iPhone, and what VoiceOver reads.

**In the pull request:** a before and an after, in one theme on one iPhone, and one more picture only for a state that
is really different. Four at most, and none of options you dropped.

## Sources

- [Widgets](https://developer.apple.com/design/human-interface-guidelines/widgets)
- [Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- [Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- [Accented rendering and Liquid Glass in widgets](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)
- [Widget backgrounds](https://developer.apple.com/documentation/widgetkit/displaying-the-right-widget-background)
- [Complications](https://developer.apple.com/design/human-interface-guidelines/complications)
- [Designing for watchOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-watchos)
- [Accessory widgets and complications](https://developer.apple.com/documentation/widgetkit/creating-accessory-widgets-and-watch-complications)
- [The label of a complication](<https://developer.apple.com/documentation/swiftui/view/widgetlabel(label:)>)
- [Keeping a widget up to date](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)
- [Always On](https://developer.apple.com/documentation/watchos-apps/designing-your-app-for-the-always-on-state)
- [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
