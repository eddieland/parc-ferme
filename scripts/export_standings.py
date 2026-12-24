#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Exports every season's standings from the Jolpica API's database download.

Run it with `uv run scripts/export_standings.py`. It writes to build/standings/, which git ignores:

- drivers.csv and constructors.csv: both tables after every round, with the final one marked.
- standings.json: only the final tables. `--update-data` also copies it to data/, which git keeps.

One download has all of it. The free one is at least 14 days old, so the API itself is asked for what is missing at
the end of the newest season, and for that season's final tables, to see whether they changed since. Every answer is
saved in build/standings/source/, and nothing in there is asked for twice: a run that stopped goes on where it was.
Delete that folder to get newer data.

The data is under CC BY-NC-SA 4.0: see data/LICENSE.md.
"""

import argparse
import csv
import datetime
import hashlib
import io
import json
import re
import shutil
import time
import urllib.error
import urllib.request
import zipfile
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "build/standings"
SOURCE = OUTPUT / "source"
SERVER = "https://api.jolpi.ca"
# The limit is 500 requests an hour, or one every 7.2 seconds.
SECONDS_BETWEEN_REQUESTS = 10
TABLES = ("drivers", "constructors")
# What the database calls a table's subject.
SUBJECTS = {"drivers": "driver", "constructors": "team"}
# The database's own numbers, and the API's letters, for a row without a position.
NOTES = {"101": "disqualified", "D": "disqualified", "102": "excluded", "E": "excluded", "-": "not classified"}
COLUMNS = {
    "drivers": [
        "season",
        "round",
        "race",
        "date",
        "final",
        "position",
        "driver",
        "nationality",
        "teams",
        "points",
        "wins",
        "note",
        "driver_id",
    ],
    "constructors": [
        "season",
        "round",
        "race",
        "date",
        "final",
        "position",
        "constructor",
        "nationality",
        "points",
        "wins",
        "note",
        "constructor_id",
    ],
}


# Fetching


def user_agent():
    """The same as AppIdentity.userAgent makes in the app."""
    text = (ROOT / "Config/App.xcconfig").read_text()
    name, version = (
        re.search(rf"^{key} *= *(.+)$", text, re.MULTILINE)[1] for key in ("APP_DISPLAY_NAME", "MARKETING_VERSION")
    )
    return f"{re.sub('[^A-Za-z0-9]', '', name)}/{version}"


def fetch(path, name):
    """The saved answer, or a new one, which is then saved."""
    file = SOURCE / name
    if not file.exists():
        file.parent.mkdir(parents=True, exist_ok=True)
        time.sleep(SECONDS_BETWEEN_REQUESTS)
        print(f"asking for {path}")
        request = urllib.request.Request(SERVER + path, headers={"User-Agent": user_agent()})
        try:
            with urllib.request.urlopen(request, timeout=120) as answer:
                body = answer.read()
        except urllib.error.HTTPError as error:
            wait = error.headers.get("Retry-After")
            later = f", in {wait} s" if wait else ""
            raise SystemExit(f"{path}: HTTP {error.code}. Run it again later{later}.") from None
        # Never leaves half a file behind under the real name.
        part = file.with_name(file.name + ".part")
        part.write_bytes(body)
        part.replace(file)
    return file


def fetch_dump():
    """The newest free download, and what the API says about it."""
    about = json.loads(fetch("/data/dumps/download/", "dumps.json").read_text())["delayed_dumps"]["csv"]
    file = fetch("/data/dumps/download/delayed/?dump_type=csv", "dump.zip")
    if hashlib.sha256(file.read_bytes()).hexdigest() != about["file_hash"]:
        raise SystemExit(f"{file} is not the file that dumps.json describes. Delete both and run again.")
    return file, about


# Reading


def read_dump(file):
    """The standings in the database, as {"drivers": [row], "constructors": [row]} with the columns above."""
    with zipfile.ZipFile(file) as archive:

        def table(name):
            with archive.open(f"formula_one_{name}.csv") as raw:
                yield from csv.DictReader(io.TextIOWrapper(raw, "utf-8", newline=""))

        years = {row["id"]: int(row["year"]) for row in table("season")}
        rounds = {
            row["id"]: {
                "season": years[row["season_id"]],
                "round": int(row["number"]),
                "race": row["name"],
                "date": row["date"],
            }
            for row in table("round")
            if row["number"]
        }
        teams = {row["id"]: row for row in table("team")}
        drivers = {row["id"]: row for row in table("driver")}
        seats = {row["id"]: row for row in table("teamdriver")}

        # The first round with each team, for each driver and season.
        first_rounds = defaultdict(dict)
        for row in table("roundentry"):
            if (race := rounds.get(row["round_id"])) is None:
                continue
            seat = seats[row["team_driver_id"]]
            joined = first_rounds[seat["driver_id"], race["season"]]
            joined[seat["team_id"]] = min(race["round"], joined.get(seat["team_id"], race["round"]))

        def rows(name):
            subject = SUBJECTS[name]
            for row in table(f"{subject}championship"):
                # The database also has the table after a Sprint. Only a round's last one names the round.
                if not row["round_id"]:
                    continue
                race = rounds[row["round_id"]]
                base = {
                    **race,
                    "final": bool(row["season_id"]),
                    "position": int(row["position"]) if row["position"] else None,
                    "points": float(row["points"]),
                    "wins": int(row["win_count"]),
                    "note": NOTES.get(row["adjustment_type"], "" if row["position"] else NOTES["-"]),
                }
                if name == "constructors":
                    yield {**base, **constructor(teams[row["team_id"]])}
                    continue
                joined = first_rounds[row["driver_id"], race["season"]]
                sofar = sorted((number, team) for team, number in joined.items() if number <= race["round"])
                driver = drivers[row["driver_id"]]
                yield {
                    **base,
                    "driver": f"{driver['forename']} {driver['surname']}",
                    "nationality": driver["nationality"],
                    "teams": [constructor(teams[team]) for _, team in sofar],
                    "driver_id": driver["reference"],
                }

        return {name: list(rows(name)) for name in TABLES}


def constructor(team):
    return {"constructor": team["name"], "nationality": team["nationality"], "constructor_id": team["reference"]}


def read_answer(name, answer, race):
    """The API's own table after one round, with the same columns."""
    lists = answer["MRData"]["StandingsTable"]["StandingsLists"]
    entries = lists[0][{"drivers": "DriverStandings", "constructors": "ConstructorStandings"}[name]] if lists else []
    if int(answer["MRData"]["total"]) != len(entries):
        raise SystemExit(f"The API gave only a part of the {name}' table.")

    def team(entry):
        return {
            "constructor": entry["name"],
            "nationality": entry["nationality"],
            "constructor_id": entry["constructorId"],
        }

    for entry in entries:
        place = entry["positionText"]
        base = {
            **race,
            "final": False,
            "position": int(place) if place.isdigit() else None,
            "points": float(entry["points"]),
            "wins": int(entry["wins"]),
            "note": NOTES.get(place, ""),
        }
        if name == "constructors":
            yield {**base, **team(entry["Constructor"])}
        else:
            driver = entry["Driver"]
            yield {
                **base,
                "driver": f"{driver['givenName']} {driver['familyName']}",
                "nationality": driver["nationality"],
                "teams": [team(each) for each in entry["Constructors"]],
                "driver_id": driver["driverId"],
            }


def newest(tables, today):
    """The tables, with the rounds that were run after the download was made."""
    year = max(row["season"] for row in tables["drivers"])
    # A season that began after the download is not in it at all.
    for season in range(year, today.year + 1):
        races = json.loads(fetch(f"/ergast/f1/{season}/races/?limit=100", f"{season}-races.json").read_text())
        past = [
            {"season": season, "round": int(race["round"]), "race": race["raceName"], "date": race["date"]}
            for race in races["MRData"]["RaceTable"]["Races"]
            if race["date"] < today.isoformat()
        ]
        for name in TABLES:
            rows = tables[name]
            have = {row["round"] for row in rows if row["season"] == season}
            for race in past:
                # The last round again, although the download has it: a result can change afterwards.
                if race["round"] in have and race != past[-1]:
                    continue
                path = f"{season}/{race['round']}/{name[:-1]}standings"
                answer = fetch(f"/ergast/f1/{path}/?limit=100", path.replace("/", "-") + ".json")
                new = list(read_answer(name, json.loads(answer.read_text()), race))
                if not new:
                    print(f"note: the API has no {name}' table after {season} round {race['round']}")
                    continue
                old = [row for row in rows if (row["season"], row["round"]) == (season, race["round"])]
                if old:
                    report_changes(name, old, new)
                rows[:] = [row for row in rows if row not in old] + new
            last = max((row["round"] for row in rows if row["season"] == season), default=None)
            for row in rows:
                if row["season"] == season:
                    row["final"] = row["round"] == last and last == int(races["MRData"]["total"])
    return tables


def report_changes(name, old, new):
    key = f"{name[:-1]}_id"
    fields = ("position", "points", "wins", "note")
    before, after = ({row[key]: tuple(row[field] for field in fields) for row in rows} for rows in (old, new))
    changed = {each for each in before.keys() | after.keys() if before.get(each) != after.get(each)}
    where = f"{name} {new[0]['season']} round {new[0]['round']}"
    print(f"{where}: {len(changed)} rows differ between the download and the API today, which counts")
    for each in sorted(changed):
        print(f"  {each}: {before.get(each)} -> {after.get(each)}")


# Writing


def in_order(rows, name):
    return sorted(
        rows,
        key=lambda row: (
            row["season"],
            row["round"],
            row["position"] is None,
            row["position"] or 0,
            -row["points"],
            row[name[:-1]],
        ),
    )


def number(points):
    """As short as it can be. A shared drive or fastest lap gives thirds and sevenths, saved with two places."""
    points = round(points, 2)
    return int(points) if points == int(points) else points


def write_csv(name, rows):
    with (OUTPUT / f"{name}.csv").open("w", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, COLUMNS[name], lineterminator="\n", extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            values = {**row, "final": "yes" if row["final"] else "no", "points": number(row["points"])}
            if name == "drivers":
                values["teams"] = " / ".join(team["constructor"] for team in row["teams"])
            writer.writerow(values)


def compact(tables, about, today):
    """The final tables as JSON, with one line for each row, so that a later change is easy to see."""
    finals = {name: [row for row in tables[name] if row["final"]] for name in TABLES}
    drivers = {row["driver_id"]: [row["driver"], row["nationality"]] for row in finals["drivers"]}
    teams = {
        team["constructor_id"]: [team["constructor"], team["nationality"]]
        for team in [*finals["constructors"], *(team for row in finals["drivers"] for team in row["teams"])]
    }

    def line(value):
        return json.dumps(value, ensure_ascii=False, separators=(",", ":"))

    def names(values):
        return "{\n" + ",\n".join(f"{line(key)}:{line(values[key])}" for key in sorted(values)) + "\n}"

    def table(name, year):
        lines = []
        for row in finals[name]:
            if row["season"] != year:
                continue
            values = [row["position"], row[f"{name[:-1]}_id"], number(row["points"]), row["wins"]]
            if name == "drivers":
                values.append([team["constructor_id"] for team in row["teams"]])
            lines.append(line(values + ([row["note"]] if row["note"] else [])))
        return "[\n" + ",\n".join(lines) + "\n]" if lines else "[]"

    seasons = []
    for year in sorted({row["season"] for row in finals["drivers"]}):
        last = next(row for row in finals["drivers"] if row["season"] == year)
        seasons.append(
            f'{{"year":{year},"rounds":{last["round"]},"race":{line(last["race"])},"date":{line(last["date"])},\n'
            f'"drivers":{table("drivers", year)},\n"constructors":{table("constructors", year)}}}'
        )
    head = {
        "source": "https://github.com/jolpica/jolpica-f1",
        "license": "CC BY-NC-SA 4.0, https://creativecommons.org/licenses/by-nc-sa/4.0/",
        "database": about["uploaded_at"][:10],
        "made": today.isoformat(),
    }
    fields = [f"{line(key)}:{line(value)}" for key, value in head.items()]
    fields += [f'"driverNames":{names(drivers)}', f'"constructorNames":{names(teams)}']
    fields.append('"seasons":[\n' + ",\n".join(seasons) + "\n]")
    return "{\n" + ",\n".join(fields) + "\n}\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--update-data", action="store_true", help="also replace data/standings.json")
    arguments = parser.parse_args()
    file, about = fetch_dump()
    # The day the saved answers are from, so that a later run with the same ones does not pass them off as newer.
    today = datetime.datetime.fromtimestamp((SOURCE / "dumps.json").stat().st_mtime, datetime.UTC).date()
    print(f"the download is from {about['uploaded_at'][:10]}")
    tables = newest(read_dump(file), today)
    for name in TABLES:
        tables[name] = in_order(tables[name], name)
        write_csv(name, tables[name])
        print(f"{name}: {len(tables[name])} rows, {sum(row['final'] for row in tables[name])} of them final")
    (OUTPUT / "standings.json").write_text(compact(tables, about, today), encoding="utf-8")
    if arguments.update_data:
        shutil.copyfile(OUTPUT / "standings.json", ROOT / "data/standings.json")


if __name__ == "__main__":
    main()
