# Country flags

Small cloth flags for the countries that hold a race, to stand beside the race's name. The cloth is from the same world
as the sheet on the car: a thick dark outline, soft folds and a slight wave.

- `cloth.png`: one blank white flag, drawn with an image model. It is the only drawn part.
- `<code>.svg`: each country's flat flag, named by its two-letter ISO code. These are vector shapes, from the official
  colours and proportions. **Never let an image model draw a flag:** it gets stars, emblems and colours wrong.
- `print.py`: bends each flat flag to the cloth and multiplies the folds over it.

## Making them again

It needs [uv](https://docs.astral.sh/uv/). Do not edit the made pictures by hand.

```sh
uv run design/flags/print.py                 # every flag, 96 pixels high, into the package
uv run design/flags/print.py jp sa           # only these
uv run design/flags/print.py --large FOLDER  # 640 pixels high, to look at closely
```

To add a country, add its SVG, run the script, and add its names to `CountryFlag.swift` in the package. The view box is
`0 0 2000 1000`, with the hoist on the left. Start the file with a comment that names the source and says what was
adapted. Then look at it 60 pixels high, which is 20 points.

## Saudi Arabia

The flag carries the Islamic creed. So:

- Never mirror it, crop it, redraw the text or put anything over it. That includes right-to-left layouts.
- No fold crosses the text or the sword: the script keeps the cloth's shading to the two ends (`FLAT_MIDDLE`).
- The letters are not thickened to read better when small.
- The government's guideline also rules out using the flag as a trademark or in advertising, and decorating its edges.
  Use it only to say where a race is held.

## Sources

The cloth is 2 long by 1 high. A flag of another shape is fitted without stretching its emblem: stripes keep their
shares, and emblems keep their shape and their size to the height.

`ar`, `de`, `fr`, `in`, `kr`, `ma`, `my`, `nl`, `rw`, `th` and `za` are for later: these countries hold no race in the
2027 calendar, but may again, or for the first time. The other 22 do.

| Flag | Source | Adapted or simplified |
| :--- | :--- | :--- |
| `ae` UAE | Federal flag guidelines | Nothing |
| `ar` Argentina | Decree 1650/2010 and standard IRAM-DEF D 7677:2002 | From 5:8; simpler face on the sun |
| `at` Austria | Defence ministry flag order, 63/2018 | From 2:3 |
| `au` Australia | Flags Act 1953, Schedule 1, and the government's flag booklet | Nothing |
| `az` Azerbaijan | Constitutional Law 1331-VKQ, 2018 | Nothing |
| `be` Belgium | Protocol guide, second-hand | From 13:15 |
| `bh` Bahrain | Decree-Law 4 of 2002, second-hand; Pantone 485 C as reported | From 3:5; the white part keeps its size |
| `br` Brazil | Laws 5.700/1971 and 8.421/1992 | From 7:10, with more green at the ends; no motto |
| `ca` Canada | Canadian Heritage; Federal Identity Program red | Nothing |
| `cn` China | National Flag Law and its construction note | From 2:3 |
| `de` Germany | Order on the German Flags, 1996, and the federal style guide | From 3:5 |
| `es` Spain | Royal Decrees 441/1981, 2964/1981 and 2267/1982 | From 2:3; simpler crowns, masonry and chains |
| `fr` France | Constitution, article 2; colours of the navy's flag book, second-hand | From 2:3 |
| `gb` UK | Flag Institute's Union Flag specification | Nothing: its 1:2 form |
| `hu` Hungary | Fundamental Law, article I, and standard MSZ 1361:2009 | Nothing: its 1:2 form |
| `in` India | Standard IS 1:1968; usual screen colours | From 2:3 |
| `it` Italy | Constitution, article 12, and the government's colours | From 2:3 |
| `jp` Japan | Act on National Flag and Anthem, 1999 | From 2:3; customary red |
| `kr` South Korea | National Flag Act, enforcement decree, articles 6 to 8 | From 2:3, with more white at the ends |
| `ma` Morocco | Dahir 1-05-99 of 2005; colours of the government's picture | From 2:3 |
| `mc` Monaco | Constitution, article 7, and the ordinance of 1881 | From 4:5; customary red |
| `mx` Mexico | Law on the Arms, Flag and Anthem, article 3 | From 4:7; fewer shapes in the arms |
| `my` Malaysia | Government specification, published by ASEAN | Nothing: its 1:2 form |
| `nl` Netherlands | Defence ministry protocol handbook | From 2:3 |
| `pt` Portugal | Decree 150 of 1911, from the Presidency's archive | From 2:3; simpler castles and rings |
| `qa` Qatar | Law 14 of 2012, annex 1, figure 6 | Nothing: its 1:2 form |
| `rw` Rwanda | Law 34/2008; usual screen colours | From 2:3 |
| `sa` Saudi Arabia | Ministry of Culture's flag guideline, 2023 | From 2:3 |
| `sg` Singapore | National Symbols Act 2022, First Schedule | From 2:3; stars measured from the Act's picture |
| `th` Thailand | Flag Act of 1979 and the colour standard of 2017 | From 2:3 |
| `tr` Türkiye | Flag Law 2893 and its table; commonly published red | From 2:3; no white hem at the hoist |
| `us` USA | Executive Order 10834 and the State Department's colours | From 10:19 |
| `za` South Africa | Constitution, Schedule 1, and the government's colours | From 2:3, with flatter arms |

The outlines of the Canadian leaf, the Brazilian stars, the Spanish lion, the Mexican arms and the Saudi text and sword
come from public domain files on Wikimedia Commons, named in each SVG. So do two measurements that the official texts do
not give: the inner arc of the Malaysian crescent and the width of the ring around the Rwandan sun.
