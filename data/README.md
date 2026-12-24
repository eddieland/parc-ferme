# Final standings since 1950

`standings.json` has the final table of every Formula 1 season from 1950 to 2026: 3,131 rows for drivers, and 924 for
constructors, whose championship began in 1958. It is 207 KB, or 39 KB compressed. No target contains it, so the app
does not show it or grow by it.

**The data is under CC BY-NC-SA 4.0, not under this repository's MIT License:** see [LICENSE.md](LICENSE.md).

## Format

There is one line for each row, so that a change is easy to review.

- `source`, `license`, `database` (the day of Jolpica's download) and `made` (the day of the export).
- `driverNames` and `constructorNames`: an ID, then the name and the nationality.
- `seasons`: `year`, the number of `rounds`, the last `race` and its `date`, and two tables:
  - `drivers`: place, ID, points, wins, and the constructors in the order of the first entry with each.
  - `constructors`: place, ID, points and wins.

The place is `null` for someone without one. A note then ends the row: `disqualified`, `excluded`, or `not classified`,
which mostly means no points before 2002, and no finish since. Points are those that counted, after dropped results.

## Make it again

```sh
uv run scripts/export_standings.py --update-data
```

This sends about 5 requests, and saves the answers in `build/standings/source/`. Another run uses those again, so delete
that folder first to get newer data. The script also writes both tables after every round to `build/standings/`, as two
CSV files of 4.4 MB together. They stay out of git. To compare places, points and wins with a second source:

```sh
git clone --depth 1 https://github.com/f1db/f1db build/f1db
uv run scripts/compare_standings.py build/f1db
```

## What does not agree

Compared with [f1db](https://github.com/f1db/f1db) on 2026-12-24. The champions of all 77 and 69 seasons agree, and so
do the points of all drivers but five. The values here are Jolpica's, also where they are probably wrong. Its live API
gave the same ones on that day.

**Points that look wrong in Jolpica.** From 1967 to 1977 its own race results and rules give f1db's numbers.

| Season | Who | Here | f1db | Why |
| --- | --- | --- | --- | --- |
| 1955 | Farina, Trintignant | 9, 10 | 10.33, 11.33 | Two shared drives in one race, and only one counted |
| 1961 | Ferrari, Lotus-Climax | 45, 35 | 40, 32 | A constructor's win was 8 points, not a driver's 9 |
| 1967 | Jack Brabham, Brabham-Repco | 48, 67 | 46, 63 | Dropped results |
| 1969 | Brabham-Ford | 51 | 49 | Dropped results |
| 1970 | Ferrari | 55 | 52 | Dropped results |
| 1971 | March-Ford | 34, 3rd | 33, 4th | Dropped results; level with Ferrari, which is 3rd in f1db |
| 1972 | McLaren | 49 | 47 | Dropped results |
| 1973 | Lotus, Tyrrell | 91, 80 | 92, 82 | Dropped results |
| 1974 | McLaren, Tyrrell | 72, 51 | 73, 52 | Dropped results |
| 1977 | Lauda, Reutemann, Ferrari, McLaren | 70, 41, 84, 56 | 72, 42, 95, 60 | Dropped results |
| 1995 | Benetton, Williams | 147, 118 | 137, 112 | Points taken away after Brazil |
| 2000 | McLaren | 162 | 152 | Points taken away after Austria |

**Teams counted differently.** f1db has a constructor for each pair of chassis and engine, as the rules did.

- **1982 to 1985:** teams that changed engines during the season are one row here and two in f1db: Brabham in 1982 (41
  points, or 22 and 19), Lotus and Williams in 1983, Arrows in 1984, Tyrrell in 1985. That moves other teams' places.
- **1991:** Lola and Larrousse have a point each here. In f1db Lola has both.
- **2006:** MF1 and Spyker MF1 are two teams here and one in f1db. Neither scored.
- **2018:** Force India has 111 points here. In f1db the first team was excluded with none, and the one after it has 52,
  so 7th and not 5th.

**Places on equal points.** f1db lets drivers share a place up to 1994 and in 1997, and constructors in some seasons.
Here better results decide. Where both give an order, it differs for Trulli and Magnussen in 1998, for Alesi, Panis,
Gené and de la Rosa in 1999, and for van der Garde and Kovalainen in 2013.

**Places without points.** In 2000 and 2001 f1db gives a place to 15 drivers and 3 constructors who scored nothing, such
as Alesi in 2000 and Alonso in 2001. Here they have none.

**Names and nationalities.** Each ID has one of both for all years. So Alfa Romeo is Swiss even in 1950, and ATS is
Italian also as the German team from 1978. f1db gives another nationality for Bellasi, Behra-Porsche, Marussia, Tec-Mec,
Gachot, La Caze, Schroeder, Swaters and Thiele too.

**After each round, in the CSV files only.** Jolpica applies a later decision to the whole season:

- Michael Schumacher has no place in any table of 1997. In f1db he has one until the last race, and led before it.
- The 15 points that Racing Point lost during 2020 are missing from the first round on. In f1db they go after round 4.
- McLaren has no place in any table of 2007, in f1db too.

f1db has no row for Benetton and Williams after the first round of 1995, and other places for Minardi, Friesacher,
Monteiro and Albers in some of the first six rounds of 2005.
