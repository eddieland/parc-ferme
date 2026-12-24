#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Compares what export_standings.py wrote with f1db, a second source that is made independently.

    git clone --depth 1 https://github.com/f1db/f1db <folder>
    uv run scripts/compare_standings.py <folder>

It compares the position, points and wins of every driver and constructor after every round, prints what differs in
the final tables, and writes every difference to build/standings/differences.csv. It changes nothing: a difference is
for a person to look at. The kinds of difference are:

- points, wins, position: a real disagreement.
- row: only one of the two has this driver or constructor.
- tie, shared: equal points, and one of the two gives equal places for them.
- tie, order: equal points, and the two put them in another order.
- no points: one of the two gives a place to someone without points, and the other does not.
"""

import csv
import sys
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent.parent / "build/standings"
TABLES = ("drivers", "constructors")
# The same driver under two names: ours, then the one in f1db.
DRIVER_ALIASES = {
    "ahrens": "kurt-ahrens-jr",
    "bechem": "karl-gunther-bechem",
    "bira": "birabongse-bhanudej",
    "cabantous": "yves-giraud-cabantous",
    "crossley": "geoffrey-crossley",
    "cruz": "adolfo-schwelm-cruz",
    "fangio": "juan-manuel-fangio",
    "filippis": "maria-teresa-de-filippis",
    "fontes": "asdrubal-fontes-bayardo",
    "foyt": "anthony-joseph-foyt",
    "galvez": "oscar-alfredo-galvez",
    "graffenried": "emmanuel-de-graffenried",
    "hans_stuck": "hans-stuck",
    "jerry_unser": "jerry-unser-jr",
    "lehto": "jj-lehto",
    "ramos": "hermano-da-silva-ramos",
    "sainz": "carlos-sainz-jr",
    "tomaso": "alejandro-de-tomaso",
    "webb": "spider-webb",
    "zanardi": "alex-zanardi",
}
# The same for a constructor's chassis, where the names differ. Some hold only for some seasons.
TEAM_ALIASES = {
    "alfa": ["alfa-romeo"],
    "ats": ["ats-wheels"],
    "larrousse": ["lola", "venturi"],
    "leyton": ["leyton-house"],
    "manor": ["marussia"],
    "mclaren-seren": ["mclaren-serenissima"],
    "mf1": ["midland"],
    "rb": ["racing-bulls"],
    "sauber": ["kick-sauber"],
    "team_lotus": ["lotus"],
    "williams": ["frank-williams-racing-cars"],
}


def read_list(file):
    """A YAML file that is one flat list, which is all that is needed here."""
    items = []
    if not file.exists():
        return items
    for line in file.read_text(encoding="utf-8").splitlines():
        if line.startswith("- "):
            items.append({})
        key, _, value = line[2:].partition(":")
        items[-1][key] = value.strip().strip('"')
    return items


def read_fields(file):
    lines = file.read_text(encoding="utf-8").splitlines()
    return {key: value.strip().strip('"') for key, _, value in (line.partition(":") for line in lines)}


def plain(name):
    letters = unicodedata.normalize("NFKD", name.replace("ø", "o").replace("ß", "ss"))
    return "".join(letter for letter in letters.lower() if letter.isascii() and letter.isalnum())


def read_other(folder):
    """{(table, year, round): {id: (position, points, wins)}}, where round 0 is the season's final table."""
    tables = {}
    for season in sorted((folder / "src/data/seasons").iterdir()):
        year = int(season.name)
        wins = {name: Counter() for name in TABLES}

        def table(place, name, wins=wins):
            rows = {}
            for row in read_list(place / f"{name[:-1]}-standings.yml"):
                key = row["driverId"] if name == "drivers" else team_id(row)
                position = int(row["position"]) if row["position"].isdigit() else None
                if key in rows:
                    # Force India in 2018 is there twice: as the team that was excluded, and as the one after it.
                    key += " (excluded)" if position is None else " (again)"
                rows[key] = (position, float(row["points"]), wins[name][key])
            return rows

        for race in sorted((season / "races").iterdir()):
            winners = [row for row in read_list(race / "race-results.yml") if row["position"] == "1"]
            wins["drivers"].update(row["driverId"] for row in winners)
            wins["constructors"].update({team_id(row) for row in winners})
            for name in TABLES:
                tables[name, year, int(race.name.split("-")[0])] = table(race, name)
        for name in TABLES:
            tables[name, year, 0] = table(season, name)
    return tables


def team_id(row):
    return f"{row['constructorId']}+{row['engineManufacturerId']}"


def read_ours():
    """The same shape, from the CSV files, with the names to match by."""
    tables = defaultdict(dict)
    names = {}
    for name in TABLES:
        with (OUTPUT / f"{name}.csv").open(encoding="utf-8", newline="") as file:
            for row in csv.DictReader(file):
                key = row[f"{name[:-1]}_id"]
                names[name, key] = row[name[:-1]]
                values = (int(row["position"]) if row["position"] else None, float(row["points"]), int(row["wins"]))
                tables[name, int(row["season"]), int(row["round"])][key] = values
                if row["final"] == "yes":
                    tables[name, int(row["season"]), 0][key] = values
    return tables, names


def match_drivers(ours, folder):
    """{our ID: the one in f1db}. A driver that f1db does not have keeps ours, with a question mark."""
    theirs = defaultdict(set)
    for file in (folder / "src/data/drivers").glob("*.yml"):
        driver = read_fields(file)
        for name in (driver["name"], driver["fullName"], f"{driver['firstName']} {driver['lastName']}"):
            theirs[plain(name)].add(driver["id"])
    matches = {}
    for (table, key), name in ours.items():
        if table == "drivers":
            found = {DRIVER_ALIASES[key]} if key in DRIVER_ALIASES else theirs[plain(name)]
            matches[key] = next(iter(found)) if len(found) == 1 else f"? {key}"
    return matches


def match_teams(ours, theirs):
    """{our ID: the one in f1db}, for one table.

    An f1db constructor is always a chassis and an engine. Ours is one or the other: where it is only a chassis that
    raced with two engines, it is matched with the one that has more points, and the other is left over.
    """
    matches = {}
    left = sorted(theirs, key=lambda each: -theirs[each][1])
    for part in (lambda each: each, lambda each: each.split("+")[0]):
        for key in ours:
            wanted = [plain(name) for name in (key, *TEAM_ALIASES.get(key, []))]
            found = next((each for name in wanted for each in left if plain(part(each)) == name), None)
            if key not in matches and found:
                matches[key] = found
                left.remove(found)
    return {key: matches.get(key, f"? {key}") for key in ours}


def differences(ours, theirs, drivers):
    """(table, year, round, ID, what, ours, theirs) for everything that is not the same."""
    for table, year, number in sorted(ours.keys() | theirs.keys()):
        mine, other = ours.get((table, year, number), {}), theirs.get((table, year, number), {})
        where = (table, year, number)
        if not mine or not other:
            if mine or other:
                yield *where, "", "table", "yes" if mine else "none", "yes" if other else "none"
            continue
        names = drivers if table == "drivers" else match_teams(mine, other)
        mine = {names[key]: values for key, values in mine.items()}
        for key in sorted(mine.keys() | other.keys()):
            if key not in other and mine[key][0] is None and mine[key][1] == 0:
                continue  # f1db lists only who has a position.
            if key not in mine or key not in other:
                values = [str(rows.get(key, "none")) for rows in (mine, other)]
                yield *where, key, "row", *values
                continue
            for what, one, two in zip(("position", "points", "wins"), mine[key], other[key], strict=True):
                if one != two:
                    yield *where, key, kind_of_place(key, mine, other) if what == "position" else what, one, two


def kind_of_place(key, mine, other):
    """Why the two places differ: see the top of this file."""
    (one, points, _), (two, other_points, _) = mine[key], other[key]
    if points != other_points:
        return "position"
    if one is None or two is None:
        return "position" if points else "no points"
    for rows in (mine, other):
        placed = [values for values in rows.values() if values[0] is not None]
        ahead = sum(values[1] > points for values in placed)
        level = sum(values[1] == points for values in placed)
        if not all(ahead < place <= ahead + level for place in (one, two)):
            return "position"
    shared = any(Counter(values[0] for values in rows.values())[rows[key][0]] > 1 for rows in (mine, other))
    return "tie, shared" if shared else "tie, order"


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    folder = Path(sys.argv[1])
    ours, names = read_ours()
    theirs = read_other(folder)
    drivers = match_drivers(names, folder)
    found = list(differences(ours, theirs, drivers))
    with (OUTPUT / "differences.csv").open("w", encoding="utf-8", newline="") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["table", "season", "round (0 = final)", "f1db_id", "what", "ours", "f1db"])
        writer.writerows(found)

    for table in TABLES:
        years = sorted({year for name, year, number in ours if name == table and number == 0})
        leaders = Counter()
        for year in years:
            champions = [
                {key for key, values in rows.get((table, year, 0), {}).items() if values[0] == 1}
                for rows in (ours, theirs)
            ]
            tables = [rows[table, year, 0] for rows in (ours, theirs)]
            matches = drivers if table == "drivers" else match_teams(*tables)
            mine = {matches[key] for key in champions[0]}
            leaders[mine == champions[1] and len(mine) == 1] += 1
        print(f"{table}: {len(years)} seasons, the same champion in {leaders[True]}")
        for final in (True, False):
            rows = [row for row in found if row[0] == table and (row[2] == 0) == final]
            counts = Counter(row[4] for row in rows)
            print(f"  {'final tables' if final else 'after each round'}: {dict(sorted(counts.items()))}")
            for _, year, _, key, what, one, two in rows if final else []:
                if what not in ("tie, shared", "no points"):
                    print(f"    {year} {key}: {what} {one}, f1db {two}")


if __name__ == "__main__":
    main()
