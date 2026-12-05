#!/usr/bin/env python3
"""github-stats.py: the numbers behind the GitHub desktop widget (contribution graph, streak, repos, stars, followers).

  github-stats.py USER [--weeks N] [--force]     one line of JSON on stdout

Only PUBLIC data, no sign-in: the contribution graph is the page github.com/users/USER/contributions (the same one a profile shows),
the rest comes from api.github.com. The answer is cached for 30 minutes in ~/.cache/island/github-USER.json, so the widget can ask as
often as it likes without hitting GitHub's limit (60 requests an hour without a sign-in). With no network the last answer is
returned with "stale": true; with nothing cached the answer is {"error": "..."}.

Output: { user, total, longest, current, last: "YYYY-MM-DD" (the last day the graph covers: the widget names the months from it),
          weeks: [[level 0-4 or -1 for "no such day", x7], ...] (oldest first, Sunday on top),
          repos, stars, followers, fetched, stale }
"""
import datetime
import json
import os
import re
import sys
import urllib.error
import urllib.request

TTL = 30 * 60
UA = "Halcyon-desktop-widget (+https://github.com/X-netrunner/Halcyon)"


def cache_path(user):
    d = os.path.join(os.path.expanduser("~"), ".cache", "island")
    os.makedirs(d, exist_ok=True)
    return os.path.join(d, "github-%s.json" % re.sub(r"[^A-Za-z0-9-]", "_", user))


def get(url, timeout=12):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "text/html,application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", "replace")


def parse_contributions(html):
    """(total or None, [(date, level, count)] oldest first). Works on the profile's contribution page."""
    days = {}
    for m in re.finditer(r"<td\b[^>]*>", html):
        tag = m.group(0)
        d = re.search(r'data-date="(\d{4}-\d{2}-\d{2})"', tag)
        lv = re.search(r'data-level="(\d)"', tag)
        if not d or not lv:
            continue
        ident = re.search(r'\bid="([^"]+)"', tag)
        days[d.group(1)] = {"level": int(lv.group(1)), "id": ident.group(1) if ident else "", "count": None}
    # the exact number of contributions of a day is in the tooltip that points at the cell
    by_id = {v["id"]: k for k, v in days.items() if v["id"]}
    for m in re.finditer(r'<tool-tip\b[^>]*\bfor="([^"]+)"[^>]*>\s*([^<]*?)\s*</tool-tip>', html):
        k = by_id.get(m.group(1))
        if k is None:
            continue
        n = re.match(r"(\d[\d,]*)\s+contribution", m.group(2))
        days[k]["count"] = int(n.group(1).replace(",", "")) if n else 0
    t = re.search(r"([\d,]+)\s+contributions?\s+in\s+the\s+last\s+year", html, re.S)
    total = int(t.group(1).replace(",", "")) if t else None
    out = []
    for k in sorted(days):
        v = days[k]
        c = v["count"] if v["count"] is not None else (1 if v["level"] > 0 else 0)
        out.append((k, v["level"], c))
    return total, out


def streaks(days, today=None):
    """(longest, current) in days in a row with at least one contribution. A today that has none yet does not break the streak."""
    today = today or datetime.date.today()
    longest = run = 0
    prev = None
    for k, _lv, c in days:
        d = datetime.date.fromisoformat(k)
        if c > 0:
            run = run + 1 if prev is not None and (d - prev).days == 1 else 1
            longest = max(longest, run)
            prev = d
        else:
            run = 0
            prev = None
    cur = 0
    have = {k: c for k, _lv, c in days}
    d = today
    if have.get(d.isoformat(), 0) == 0:
        d -= datetime.timedelta(days=1)
    while have.get(d.isoformat(), 0) > 0:
        cur += 1
        d -= datetime.timedelta(days=1)
    return longest, cur


def to_weeks(days, keep):
    """Columns of 7 (Sunday first), oldest first, the last `keep` of them. -1 = a day that does not exist (before the first / after today)."""
    if not days:
        return []
    first = datetime.date.fromisoformat(days[0][0])
    lead = (first.weekday() + 1) % 7            # Monday=0 -> Sunday-first index
    cells = [-1] * lead + [lv for _k, lv, _c in days]
    while len(cells) % 7:
        cells.append(-1)
    weeks = [cells[i:i + 7] for i in range(0, len(cells), 7)]
    return weeks[-keep:]


def fetch(user, weeks):
    html = get("https://github.com/users/%s/contributions" % user)
    total, days = parse_contributions(html)
    if not days:
        raise ValueError("no contribution graph on that page (is the name right?)")
    if total is None:
        total = sum(c for _k, _l, c in days)
    longest, cur = streaks(days)
    out = {"user": user, "total": total, "longest": longest, "current": cur, "weeks": to_weeks(days, 53), "last": days[-1][0],
           "repos": None, "stars": None, "followers": None, "fetched": int(datetime.datetime.now().timestamp()), "stale": False}
    try:
        p = json.loads(get("https://api.github.com/users/%s" % user))
        out["repos"] = p.get("public_repos")
        out["followers"] = p.get("followers")
        if isinstance(out["repos"], int) and out["repos"] > 0:
            rs = json.loads(get("https://api.github.com/users/%s/repos?per_page=100&type=owner" % user))
            out["stars"] = sum(int(r.get("stargazers_count") or 0) for r in rs if isinstance(r, dict))
        elif out["repos"] == 0:
            out["stars"] = 0
    except (urllib.error.URLError, OSError, ValueError):
        pass                # the graph is the point: the counts stay empty (the widget hides them)
    return out


def answer(user, weeks=26, force=False):
    cp = cache_path(user)
    cached = None
    try:
        with open(cp, "r", encoding="utf-8") as f:
            cached = json.load(f)
    except (OSError, ValueError):
        pass
    now = datetime.datetime.now().timestamp()
    if cached and not force and now - cached.get("fetched", 0) < TTL:
        return cached
    try:
        out = fetch(user, weeks)
        tmp = cp + ".tmp-%d" % os.getpid()
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(out, f, separators=(",", ":"))
        os.replace(tmp, cp)
        return out
    except (urllib.error.URLError, OSError, ValueError) as e:
        if cached:
            cached["stale"] = True
            return cached
        return {"error": str(getattr(e, "reason", e))[:120]}


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    if not args or not re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})", args[0]):
        print(json.dumps({"error": "give a GitHub user name"}))
        return 2
    weeks = 26
    if "--weeks" in argv:
        try:
            weeks = int(argv[argv.index("--weeks") + 1])
        except (ValueError, IndexError):
            pass
    print(json.dumps(answer(args[0], weeks, "--force" in argv), separators=(",", ":")))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
