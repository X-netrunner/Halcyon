#!/usr/bin/env python3
"""The GitHub widget's parser (scripts/github-stats.py): graph cells, exact counts, totals, streaks, week columns. No network."""
import datetime
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("gs", os.path.join(HERE, "..", "scripts", "github-stats.py"))
gs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gs)


def page(days):
    cells, tips = [], []
    for i, (date, level, n) in enumerate(days):
        cid = "contribution-day-component-0-%d" % i
        cells.append('<td tabindex="-1" data-ix="%d" style="width: 10px" data-date="%s" id="%s" data-level="%d" role="gridcell" class="ContributionCalendar-day"></td>' % (i, date, cid, level))
        what = "No contributions" if n == 0 else ("%d contribution%s" % (n, "" if n == 1 else "s"))
        tips.append('<tool-tip id="t%d" for="%s" popover="manual" data-direction="n">%s on a day.</tool-tip>' % (i, cid, what))
    return "<h2 class=\"f4\">\n  1,025 contributions\n  in the last year\n</h2><table><tr>" + "".join(cells) + "</tr></table>" + "".join(tips)


class Github(unittest.TestCase):
    def test_parse(self):
        days = [("2026-11-25", 0, 0), ("2026-11-26", 2, 3), ("2026-11-27", 1, 1), ("2026-11-28", 4, 1200)]
        total, out = gs.parse_contributions(page(days))
        self.assertEqual(total, 1025)
        self.assertEqual(out, [("2026-11-25", 0, 0), ("2026-11-26", 2, 3), ("2026-11-27", 1, 1), ("2026-11-28", 4, 1200)])

    def test_attribute_order_does_not_matter(self):
        html = '<td id="x" data-level="3" data-date="2026-01-02"></td><tool-tip for="x">7 contributions on January 2nd.</tool-tip>'
        total, out = gs.parse_contributions(html)
        self.assertIsNone(total)
        self.assertEqual(out, [("2026-01-02", 3, 7)])

    def test_nothing_on_the_page(self):
        self.assertEqual(gs.parse_contributions("<html>Not Found</html>"), (None, []))

    def test_streaks(self):
        d = lambda s, c: (s, 1 if c else 0, c)
        days = [d("2026-11-20", 1), d("2026-11-21", 1), d("2026-11-22", 0), d("2026-11-23", 2), d("2026-11-24", 1),
                d("2026-11-25", 1), d("2026-11-26", 1), d("2026-11-27", 1), d("2026-11-28", 0)]
        longest, cur = gs.streaks(days, today=datetime.date(2026, 11, 28))
        self.assertEqual(longest, 5)
        self.assertEqual(cur, 5)            # today has nothing yet: yesterday's run still counts
        longest, cur = gs.streaks(days, today=datetime.date(2026, 11, 29))
        self.assertEqual(cur, 0)            # a whole empty day (the 28th) has passed

    def test_week_columns(self):
        # 2026-11-26 is a Thursday: 4 empty cells (Sun..Wed) lead, then the days, padded to a full week
        days = [("2026-11-26", 1, 1), ("2026-11-27", 2, 2), ("2026-11-28", 3, 3), ("2026-11-29", 4, 4), ("2026-11-30", 0, 0)]
        weeks = gs.to_weeks(days, 10)
        self.assertEqual(weeks[0], [-1, -1, -1, -1, 1, 2, 3])
        self.assertEqual(weeks[1], [4, 0, -1, -1, -1, -1, -1])
        self.assertEqual(len(gs.to_weeks(days, 1)), 1)

    def test_last_day_is_reported(self):
        # the widget names the months from "last": it is the final day of the graph, and the last week column ends with it
        days = [("2026-11-26", 1, 1), ("2026-11-27", 2, 2), ("2026-11-28", 3, 3)]
        real = gs.get
        def fake(url, timeout=12):
            if "contributions" in url:
                return page(days)
            raise OSError("offline")
        gs.get = fake
        try:
            out = gs.fetch("someone", 20)
        finally:
            gs.get = real
        self.assertEqual(out["last"], "2026-11-28")
        self.assertEqual(out["weeks"][-1], [-1, -1, -1, -1, 1, 2, 3])
        self.assertEqual(datetime.date.fromisoformat(out["last"]).weekday(), 5)     # a Saturday: the last cell of a Sunday-first week

    def test_bad_name_is_refused(self):
        self.assertEqual(gs.main(["../etc/passwd"]), 2)
        self.assertEqual(gs.main([]), 2)


if __name__ == "__main__":
    unittest.main()
