---
name: native-design
description: >-
  How a widget or an app screen in this repository must look and read, from Apple's published guidelines, with a
  checklist to go through in the simulator. Use it before you add, change or review a widget, a SwiftUI screen, a theme
  or anything with Liquid Glass.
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
8. **Margins** are the system's. Only a filled row may reach into them, so that its text lines up with the rest.
9. **A tap** opens the app at what was tapped. Apple's limit for a target is 28 pt high. The rows of a medium widget may
   be 24 pt, because a wrong tap there only opens the row beside it.
10. **The gallery** gets one description for all sizes, which starts with a verb.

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

## The app

1. **Standard parts first:** `NavigationStack`, `List`, toolbars, sheets, system fonts and SF Symbols. They get Liquid
   Glass, large text, dark mode and VoiceOver without any work.
2. **Glass is for controls and navigation,** floating above the content. Never for the content itself, never glass on
   glass, and no backgrounds of our own on bars.
3. **System colours** for text and backgrounds. The theme is the tint, and the field of a card that shows the car.
4. **Targets** are at least 44 pt high.
5. **Section headers** are in title case, not capitals.

## Checklist

Look at each at real size, at arm's length, not zoomed in. Run it on the smallest and the largest iPhone.

- [ ] What do you read first? Is that what the widget is for?
- [ ] Is there empty space beside small text? Is any line too long for its width?
- [ ] Light and dark, and the clear and tinted Home Screens.
- [ ] All twelve themes. Tangerine, Workshop and Loaded are the hardest.
- [ ] The largest text size, and VoiceOver labels that make sense without the picture.
- [ ] Before, during and after a race weekend, with a time that is TBC and a race that is cancelled or not confirmed.
- [ ] 12 and 24 hour time.
- [ ] In the app: Reduce Transparency and Increase Contrast.

## Sources

- [Widgets](https://developer.apple.com/design/human-interface-guidelines/widgets)
- [Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- [Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- [Accented rendering and Liquid Glass in widgets](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)
- [Widget backgrounds](https://developer.apple.com/documentation/widgetkit/displaying-the-right-widget-background)
- [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
