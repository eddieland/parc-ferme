#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Tests data/standings.json, and how export_standings.py reads the source. `make lint` runs it, without the network."""

import csv
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

import export_standings

DATA = Path(__file__).resolve().parent.parent / "data"


class FileTests(unittest.TestCase):
    """What an app that bundles the file would rely on."""

    @classmethod
    def setUpClass(cls):
        cls.file = json.loads((DATA / "standings.json").read_text(encoding="utf-8"))
        cls.seasons = {season["year"]: season for season in cls.file["seasons"]}

    def row(self, year, table, key):
        return next(row for row in self.seasons[year][table] if row[1] == key)

    def test_carries_its_source_and_licence(self):
        self.assertIn("jolpica", self.file["source"])
        self.assertIn("CC BY-NC-SA 4.0", self.file["license"])
        self.assertIn("CC BY-NC-SA 4.0", (DATA / "LICENSE.md").read_text(encoding="utf-8"))

    def test_is_small(self):
        self.assertLess((DATA / "standings.json").stat().st_size, 250_000)

    def test_has_every_season(self):
        years = list(self.seasons)
        self.assertEqual(years, list(range(1950, years[-1] + 1)))
        self.assertGreaterEqual(years[-1], 2026)
        for year, season in self.seasons.items():
            self.assertTrue(season["drivers"], year)
            self.assertEqual(bool(season["constructors"]), year >= 1958, year)

    def test_every_table_is_in_order(self):
        for year, season in self.seasons.items():
            for table in ("drivers", "constructors") if year >= 1958 else ("drivers",):
                places = [row[0] for row in season[table] if row[0] is not None]
                with self.subTest(year=year, table=table):
                    self.assertEqual(places[0], 1)
                    self.assertEqual(places.count(1), 1)
                    # None is left out. After a shared place, the next one counts everyone before it.
                    for index, place in enumerate(places):
                        self.assertIn(place, (index + 1, places[index - 1]))
                    ids = [row[1] for row in season[table]]
                    self.assertEqual(len(ids), len(set(ids)))
                    self.assertEqual([row[0] for row in season[table][: len(places)]], places)
                    points = [row[2] for row in season[table][: len(places)]]
                    self.assertEqual(points, sorted(points, reverse=True))

    def test_no_row_is_lost(self):
        seasons = [season for year, season in self.seasons.items() if year <= 2026]
        self.assertEqual(
            [sum(len(season[each]) for season in seasons) for each in ("drivers", "constructors")], [3131, 924]
        )

    def test_every_race_has_a_winner(self):
        for year, season in self.seasons.items():
            with self.subTest(year=year):
                self.assertTrue(season["date"].startswith(f"{year}-"))
                self.assertTrue(season["race"])
                # Two drivers shared the winning car once in each of these years.
                shared = year in (1951, 1956, 1957)
                self.assertEqual(sum(row[3] for row in season["drivers"]), season["rounds"] + shared)
                if year >= 1958:
                    # Indianapolis did not count for constructors.
                    indianapolis = year <= 1960
                    self.assertEqual(sum(row[3] for row in season["constructors"]), season["rounds"] - indianapolis)

    def test_every_id_has_a_name(self):
        drivers, teams = self.file["driverNames"], self.file["constructorNames"]
        for season in self.seasons.values():
            for row in season["drivers"]:
                self.assertTrue(all(drivers[row[1]]), row)
                self.assertTrue(row[4], row)
                self.assertTrue(all(all(teams[team]) for team in row[4]), row)
            for row in season["constructors"]:
                self.assertTrue(all(teams[row[1]]), row)

    def test_what_is_easy_to_get_wrong(self):
        # Shared drives, and only the best results count.
        self.assertEqual(self.row(1956, "drivers", "fangio")[:4], [1, "fangio", 30, 3])
        self.assertEqual(self.row(1988, "drivers", "senna")[:3], [1, "senna", 90])
        self.assertEqual(self.row(1988, "drivers", "prost")[:3], [2, "prost", 87])
        # Half points, and a title won by one of them.
        self.assertEqual(self.row(1984, "drivers", "lauda")[2], 72)
        self.assertEqual(self.row(1984, "drivers", "prost")[2], 71.5)
        # Taken out of the table: one keeps the points, the other does not.
        self.assertEqual(self.row(1997, "drivers", "michael_schumacher")[::2], [None, 78, ["ferrari"]])
        self.assertEqual(self.row(1997, "drivers", "michael_schumacher")[-1], "disqualified")
        self.assertEqual(self.row(2007, "constructors", "mclaren")[::2], [None, 0, "excluded"])
        # Equal points: more wins, then more second places.
        self.assertEqual([row[1] for row in self.seasons[2007]["drivers"][1:3]], ["hamilton", "alonso"])
        # Sprints count.
        self.assertEqual(self.row(2021, "drivers", "max_verstappen")[:3], [1, "max_verstappen", 395.5])
        self.assertEqual(self.row(2026, "drivers", "antonelli")[:4], [1, "antonelli", 442, 10])


class ReadingTests(unittest.TestCase):
    """An invented season of two rounds, the first with a Sprint, in the database's format."""

    TABLES = {
        "season": [{"id": 1, "year": 2030}],
        "round": [
            {"id": 1, "season_id": 1, "number": 1, "name": "First Grand Prix", "date": "2030-03-10"},
            {"id": 2, "season_id": 1, "number": 2, "name": "Last Grand Prix", "date": "2030-12-08"},
            {"id": 3, "season_id": 1, "number": "", "name": "Cancelled Grand Prix", "date": "2030-06-09"},
        ],
        "team": [
            {"id": 1, "name": "Red", "nationality": "Italian", "reference": "red"},
            {"id": 2, "name": "Blue", "nationality": "French", "reference": "blue"},
        ],
        "driver": [{"id": 1, "forename": "Alex", "surname": "Ek", "nationality": "Swedish", "reference": "ek"}],
        "teamdriver": [{"id": 1, "driver_id": 1, "team_id": 2}, {"id": 2, "driver_id": 1, "team_id": 1}],
        "roundentry": [
            {"round_id": 2, "team_driver_id": 2},
            {"round_id": 1, "team_driver_id": 1},
            {"round_id": 3, "team_driver_id": 2},
        ],
    }
    COLUMNS = ("driver_id", "team_id", "round_id", "season_id", "position", "points", "win_count", "adjustment_type")

    def read(self, drivers, teams):
        tables = self.TABLES | {
            name: [dict(zip(self.COLUMNS, row, strict=True)) for row in rows]
            for name, rows in (("driverchampionship", drivers), ("teamchampionship", teams))
        }
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder) / "dump.zip"
            with zipfile.ZipFile(file, "w") as archive:
                for name, rows in tables.items():
                    text = io.StringIO()
                    writer = csv.DictWriter(text, list(rows[0]))
                    writer.writeheader()
                    writer.writerows(rows)
                    archive.writestr(f"formula_one_{name}.csv", text.getvalue())
            return export_standings.read_dump(file)

    def test_reads_the_table_after_each_round(self):
        tables = self.read(
            drivers=[(1, "", "", "", 1, 8, 0, 0), (1, "", 1, "", 1, 33, 1, 0), (1, "", 2, 1, "", 45.5, 1, 101)],
            teams=[("", 1, 2, 1, 1, 12.5, 0, 0), ("", 2, 2, 1, "", 0, 0, 0)],
        )
        # The row after the Sprint has no round, and is left out.
        first, last = tables["drivers"]
        self.assertEqual((first["round"], first["final"], first["position"], first["points"]), (1, False, 1, 33))
        self.assertEqual([team["constructor"] for team in first["teams"]], ["Blue"])
        self.assertEqual((last["race"], last["final"], last["position"]), ("Last Grand Prix", True, None))
        self.assertEqual([team["constructor"] for team in last["teams"]], ["Blue", "Red"])
        self.assertEqual((last["note"], last["wins"]), ("disqualified", 1))
        self.assertEqual([row["note"] for row in tables["constructors"]], ["", "not classified"])

    def test_rejects_a_part_of_an_answer(self):
        answer = {"MRData": {"total": "2", "StandingsTable": {"StandingsLists": [{"DriverStandings": [{}]}]}}}
        with self.assertRaises(SystemExit):
            list(export_standings.read_answer("drivers", answer, {}))


if __name__ == "__main__":
    unittest.main()
