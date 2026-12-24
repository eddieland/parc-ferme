# Following a series besides Formula 1

**The owner accepted option B on 2026-12-24.** [PLAN.md](../PLAN.md) has what was decided and what is built; the rest of
this page is the proposal as it was accepted. Written 2026-12-24, and every source was opened that day unless it says
otherwise. How the terms are read here is a layman's reading, not legal advice.

## In short

- **The pick is option B below:** a switch, off at first, to follow the World Endurance Championship (WEC). It brings
  its nine races as a season: dates, starts, countdowns in the free weeks, and a reminder for whoever asks.
- **It stands on a file kept by hand,** like today's big races, from the organiser's own pages. No series besides
  Formula 1 has data that is official, open, and allowed in an app like this one.
- **No sessions, standings or results of other series.** The app links to the organiser's page instead.
- **With the switch off, the app is today's,** but for the switch itself in the settings.

## What following WEC would bring

| | Worth it? | Why |
| --- | --- | --- |
| The season's calendar | Yes | Nine races, and all nine starts are already published for 2027. |
| Countdowns | Yes | Three new races fall in free weeks: Qatar, Silverstone and Spa. They fill 26 more days of 2027. |
| "Hour 3 of 6" on the widgets and the watch | Yes | The big races do it already. Qatar is run over a distance, so it is only "under way". |
| Notifications and alarms, asked for race by race | Yes | The big races do it already. |
| All sessions of a weekend | Not now | 76 a year, published only weeks before, so nine more app updates a year. |
| Standings by class | No | Four main tables, no source that may be used, and each table tells the result. |
| Results and entry lists | No | The same, and a crew of up to three in each car. A link does it better. |

## The data

### WEC

| | Source | What it is |
| --- | --- | --- |
| Dates | [Calendar news][wec-news], 12 June 2026 | Official, a web page |
| Start of each race | A page for each race, such as [Silverstone][wec-race] | Official, a web page |
| Other sessions | The same pages, and a timetable as a PDF | Official. All "TBC" for 2027 |
| Entries, standings, results | [Results][wec-results], [standings][wec-standings], [the FIA's tables][fia-standings] | Official, web pages only |

- **There is no API.** The pages have a link to a calendar file, but it answers 404 for all nine races of 2027.
- **The structured data in the pages is wrong.** It gives every start the Paris offset, which is not right for six of
  the nine races: Qatar, Silverstone, São Paulo, Austin, Fuji and Bahrain. A session without a time is there as midnight
  or noon. The printed time is right, and so is a UTC time beside it in the page's code: good to check an entry against,
  but the terms do not let the app fetch it.
- **The terms** ([legal notice][wec-terms]) allow viewing for personal use, protect the site's databases, and exclude
  public display and distribution. So the app must not fetch or copy the site. Nine dates and starts, noted by hand with
  a link to the page, is what the big races do today, with nine races of several organisers. Read strictly, the terms do
  not allow that either, and this repository is public. Only the organiser can settle it: see the questions.
- **How early:** 2027's dates came nine months before the first race. The timetables of Imola and Spa 2026 that could be
  opened are both a "V2", made about four and two weeks before the race. So session times come late, and change.
- **Who corrects them:** the organiser on the race's page, and at the track the race director with the stewards
  ([regulations][wec-rules], article 7.3.5). In 2026 the season changed too: the FIA's
  [calendar][fia-calendar] now has Barcelona and Monza, and no longer Qatar and Bahrain. With a file by hand, a
  correction needs an update of the app.
- **By hand:** nine entries once a year, eight of them new beside Le Mans, in one pull request. Then a look at the
  race's page about two weeks before each race, and a pull request only if something moved. All sessions would be 76
  entries (8 a weekend, 12 at Le Mans) and nine more pull requests.

### Four or five others

"Free" is how many races fall in a week without a Grand Prix in 2027.

| Series | Official source | Times for 2027 | May the app use it? | Free |
| --- | --- | --- | --- | --- |
| IMSA | [Site][imsa]: **could not be opened**, it refuses automated visits. [Timing archive][imsa-timing]: opened | Not seen | No: the archive forbids passing its data on without consent | About 5 of 11, from search results. One is in the app already |
| IndyCar | [Site][indy], web pages | All 18, on 15 December, but as [broadcast times][indy-times], not race starts | No: [the terms][indy-terms] forbid copying, also by hand | 10 of 18, one of them in the app already |
| Formula 2 | [Site][f2], web pages | None: it still shows 2026 | No: [the terms][f2-terms] forbid copying | 0 of 14: it always races at a Grand Prix. The 2027 dates are from search results |
| GT World Challenge Europe | [Site][gt], with a calendar file for each event | Days only, and the file ends a day early | No terms were found | 4 of 10, one of them in the app already |
| MotoGP | [Site][motogp]. The [API behind it][motogp-api] is the best data of all: every session with its offset | First round only | No: [the terms][motogp-terms] forbid passing it on, also for free. The API is undocumented | 14 of 22 |

- **None is better than WEC for a start.** For all of them the honest way is a file by hand too, from 10 entries a year
  (GT World Challenge Europe) to 22 (MotoGP), and only after asking, where the terms say no.
- **What else could not be opened:** WEC's timing archive, which asks for a human, and the calendar subscriptions of
  IndyCar and Formula 2, which another company runs.
- **Entries, standings and results** are web pages for all of them. IMSA's archive and MotoGP's API have them as data,
  under the terms above.

## How Formula 1 stays first

Today's rule stays: **from Monday until the end of race day, the week belongs to the Grand Prix.** Five of the nine WEC
races fall in such a week in 2027.

| WEC race | Start, UTC | Grand Prix that week |
| --- | --- | --- |
| Qatar 1812 km | 27 March, 10:00 | None |
| 6 Hours of Imola | 11 April, 11:00 | Japan, the same day at 06:00 |
| 6 Hours of Silverstone | 25 April, 11:30 | None |
| 6 Hours of Spa | 15 May, 12:00 | None |
| Le Mans 24 Hours | 12 June, 14:00 | None. It is in the app already |
| 6 Hours of São Paulo | 11 July, 14:30 | Austria, the same day at 13:00: they overlap |
| 6 Hours at Austin | 12 September, 18:00 | Spain, the same day at 13:00 |
| 6 Hours of Fuji | 26 September, 02:00 | Azerbaijan, the same day at 11:00 |
| 8 Hours of Bahrain | 6 November, 11:00 | São Paulo, during its Sprint and qualifying |

What somebody who follows WEC sees:

| | Free week | Shared week |
| --- | --- | --- |
| Widgets and watch | The WEC race leads, as a big race does today, with the Grand Prix in the small second line | Only the Grand Prix |
| Poster | Stays the Grand Prix. Today's row for a big race is below it | The same, with a quiet row: no countdown and no accent |
| Notifications, alarms | Only for a race that was asked for | The same. If more are planned than iOS takes, those of the Grands Prix stay |
| Hidden results | Nothing to hide: the app has no WEC results. "Hour 3 of 6" is only the clock | The same |

- **Somebody who follows nothing sees exactly today's app,** also in the three weeks above. The only new thing is one
  switch in the settings, under the one for the big races. A test should hold this: with nothing followed, what leads at
  every change in 2027, the list of big races and the reminders are the same as with today's nine entries alone.
- **The link to the organiser can show a result.** So it says so, and no widget has it.

| A shared weekend | The series' season |
| --- | --- |
| <img src="../design/drafts/series-1-shared-weekend.png" width="300" alt="The poster counts 3 days to the Austrian Grand Prix. Below it a quiet row says: 6 Hours of São Paulo, also on Sunday, 16:30."> | <img src="../design/drafts/series-2-season.png" width="300" alt="World Endurance, 2027 season: four coming races, each with the Grand Prix of its weekend, then five past races and a link to the results at fiawec.com."> |

Both are drawings, in the look of the poster and in Central European time. Their letters only stand in for the system's
own.

## How the code should change

**Grow `BigRace`, and leave the Formula 1 models alone.** What counts on Formula 1 today:

| Where | What | For other series |
| --- | --- | --- |
| Models | `SessionKind`, with one of each kind in a `Race`; a race of two hours; `Championship`, with one driver or team in a row | Leave. A qualifying for each class or a crew does not fit |
| Storage | `SeasonStore` and `SeasonUpdater`, which fetch from one API | Leave. The big races come with the app |
| Reminders | `SessionReference`, by year, race, circuit and kind | Nearly works: a big race has one already, by its name. See below |
| Widgets, watch | `UpNext`, which puts a big race before the season's next session | Works. Six to 24 hours are `BigRace.Length` already |

The smallest shape that holds several series:

- **Three optional fields in `big-races.json`:** `series`, such as `"wec"`, `followersOnly`, and `cancelled`. Le Mans
  gets only the first, so it stays for everybody. The eight others get the first two.
- **`BigRaceStore` also saves which series are followed,** none at first, and sends them to the watch as it does its
  switch. The new switch is under the one for the big races and needs it: with that one off, no race of another series
  shows, as today. So `races` is still the one list that widgets, watch and reminders read.
- **The rule for who leads does not change:** `UpNext` never lets a big race lead in the week of a Grand Prix. It and
  the reminders pass over a cancelled one.

Four places count on there being only one list, and have to change in step 1:

- **The screen with the list** reads `BigRace.bundled`. It has to leave out a series that is not followed, and for a
  follower its title, "Weeks without a Grand Prix", and its footer are no longer true.
- **`isTurnedOff` in the reminders** means "there are no big races at all". With WEC turned off alone, an alarm for one
  of its races would bring the false news that the race is gone. It has to look at the race's own series.
- **The test that refuses a race in the week of a Grand Prix** has to allow one with `followersOnly`.
- **The test for short names** allows eight letters. São Paulo and Silverstone have more, so either they get a shorter
  one or the smallest shapes get another look. The large word in the drawing of the season is this name.

And for later:

- **A second series is then more entries and one more name.** The classes of a race need no model as long as the app
  shows no results by class. If it ever did, that is a type of its own, not a stretched `Championship`.
- **If sessions ever come,** they are an optional list in the entry, each with the organiser's name for it, a start and
  a length. They are not new cases of `SessionKind`.

## How far to go

| | What | Upkeep a year | |
| --- | --- | --- | --- |
| A | Only the three WEC races in free weeks, for everybody with the big races on | 3 more entries | Cheapest, but it changes today's app for everybody, and is not a season |
| **B** | **Follow WEC: nine races, a season screen, a quiet row in shared weeks** | **9 entries, 9 looks at a page** | **The pick** |
| C | B with all sessions, and later standings | 76 sessions in place of 9 starts, 9 more updates, and a licence for the standings | Too much work for what is late, and not allowed as it stands |

**Why B:** it is a whole season for the price of a short list, every part of it is published months ahead, and nearly
all of its code is there. A leaves out five of nine races. C is where wrong times would come from.

The steps, each one small pull request:

1. **Follow WEC.** The first two fields, the eight entries, the switch, the message to the watch, and the four places
   above. It is useful alone: three more races lead in free weeks, all nine are in the list of big races, and each can
   have a reminder.
2. **The season screen,** as drawn: coming and past races, the Grand Prix of the same weekend, and the link. With it
   comes `cancelled`: such a race is struck through, as a Grand Prix is, and nothing counts down to it.
3. **The quiet row** in a shared week, below the poster, and the rule that reminders for Grands Prix stay first.

**Left out:** sessions, entries, standings, results, live timing, a WEC race on the widgets in a shared week, a setting
for the order of series, a colour or picture for each series, and any series after WEC until one season has been kept
up.

Steps 2 and 3 build on the poster, and step 2 is easier after its part for the big races. Hidden results, which are not
on `main` yet, are not touched. They are planned with a `SessionReference` as the key, which a big race has too.

## Questions for the owner

**The answers, 2026-12-24:** yes to a series without sessions, standings and results. It does not wait for the end of
the pause: it is to be ready before Qatar on 27 March 2027. The widgets show only the Grand Prix in its week. Asking the
organiser stays a must before the App Store, and is open.

1. **Is a series without standings and results worth following in this app?** If not, stay with today's big races.
2. **Before the pause or after it?** `PLAN.md` has nothing new until 11 April 2027, and Qatar is on 27 March. Without a
   rush, step 1 comes after the pause and the first race it brings is Silverstone.
3. **Is it right that the widgets show nothing of five of the nine races,** because a Grand Prix has that week?
4. **Should the organiser be asked first?** The app would do for nine WEC races what it does for Le Mans today. For an
   app of one's own the risk looks small. Before the App Store, asking is a must.

[f2]: https://www.fiaformula2.com
[f2-terms]: https://www.fiaformula2.com/en/information/terms-and-conditions.6XzLrOyLLmDREjs3oMriKp
[fia-calendar]: https://www.fia.com/events/world-endurance-championship/season-2026/races-calendar
[fia-standings]: https://www.fia.com/events/world-endurance-championship/season-2026/standings
[gt]: https://www.gt-world-challenge-europe.com/calendar
[imsa]: https://www.imsa.com
[imsa-timing]: https://imsa.results.alkamelcloud.com/noticeBoard.php
[indy]: https://www.indycar.com/schedule
[indy-terms]: https://www.indycar.com/terms-of-use
[indy-times]: https://www.indycar.com/news/2026/12/12-15-nics-broadcast-times
[motogp]: https://www.motogp.com
[motogp-api]: https://api.motogp.pulselive.com/motogp/v1/events?seasonYear=2027
[motogp-terms]: https://www.motogp.com/en/legal-notice
[wec-news]: https://www.fiawec.com/en/news/fia-wec-reveals-nine-round-2027-calendar-as-series-expands/13598
[wec-race]: https://www.fiawec.com/en/race/6-hours-of-silverstone-2027
[wec-results]: https://www.fiawec.com/en/page/resultats-1
[wec-rules]: https://www.fia.com/system/files/documents/2026_fia_world_endurance_championship_sporting_regulations_mu_v1.2wmsc.pdf
[wec-standings]: https://www.fiawec.com/en/page/manufacturers-classification
[wec-terms]: https://www.fiawec.com/en/page/mentions-legales-1
