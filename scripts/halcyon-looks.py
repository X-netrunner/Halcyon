#!/usr/bin/env python3
"""halcyon-looks.py: saved themes ("looks") for the Halcyon island.

A look remembers how your desktop is dressed (the wallpaper, the desktop and lock-screen widgets, the colours, the bar and
panel styles, the effects) under a name, so you can call it back with one click or one command.

  halcyon look list [--json]                       the saved looks (and which one is on)
  halcyon look save NAME [--parts P,P,...]         remember how it looks now (the same name = update that look)
  halcyon look apply NAME [--parts P,P,...]        put a look on (your current one is kept first: `halcyon look undo`)
  halcyon look undo                                go back to how it looked before the last apply
  halcyon look rename OLD NEW
  halcyon look delete NAME
  halcyon look export NAME [FILE]                  one .tar.gz you can hand to a friend (default: ~/NAME.halcyon-look.tar.gz)
  halcyon look import FILE [--name NAME]           add a look from such a file
  halcyon look show NAME                           what a look holds

Parts (default: all):
  wallpaper   the picture (a copy is kept inside the look, so it still works when the file is gone), blur, dimming, live wallpaper
  widgets     desktop and lock-screen widgets: which ones, where, how they look, and the saved widget looks
  colours     dark / light, accent, glass, colour boost, time-of-day tint
  bar         bar, dashboard, launcher, notification and utility styles
  effects     stars, jelly, frame, splash, lock screen look, window borders, blur, rounding, gaps

What is NEVER part of a look: names, avatar, idle / power timers, notes, calendar links, keybinds, the AI settings. A look only
changes how things look.

Looks live in ~/.local/state/island/looks/<name>/ (look.json + the wallpaper copy). Plain files, no daemon: this edits
settings.json like `halcyon profile` does and asks the island to read it again.
Options: --no-reload (change the files only), --json (list / show as JSON).
Exit status: 0 done, 1 failed, 2 usage, 3 not found.
"""
import importlib.util
import json
import os
import re
import shutil
import sys
import tarfile
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))


def _load_fx():
    spec = importlib.util.spec_from_file_location("halcyon_fx", os.path.join(HERE, "halcyon-fx.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


fx = _load_fx()
STATE = fx.STATE
LOOKS = os.path.join(STATE, "looks")
CURRENT_FILE = os.path.join(STATE, "look-current")
BEFORE = ".before"                      # the hidden look `undo` goes back to
WALLPAPER_STATE = os.path.join(STATE, "wallpaper")      # line 1 = boot id, line 2 = the picture
MAX_WALLPAPER = 80 * 1024 * 1024        # a bigger picture is only referenced by path, not copied
IMG_EXT = (".jpg", ".jpeg", ".png", ".webp", ".bmp", ".gif", ".avif")

# ------------------------------------------------------------------------------------------------ what each part holds
# (top = the keys at the top of settings.json, opt = under "opt", hy = under "hy")
PARTS = {
    "wallpaper": {
        "top": [],
        "opt": ["deskBg", "deskBlur", "deskZoom", "deskAliveSparkle", "deskDepth", "deskAlive", "deskAliveStrength", "deskAliveAuto", "deskAliveDrift", "deskAliveBehind", "deskAliveQuality", "deskAliveMotion", "deskAliveOff", "deskAliveBlink", "deskAliveBreath", "deskAliveRain", "deskAliveFire", "deskAliveSnow", "deskAlivePetals", "deskAliveFlies", "deskAliveFog", "deskAliveStars", "deskAliveMusic", "deskWall", "deskLive", "deskLivePick", "deskLiveWord", "deskStars", "deskCoverPause",
                "widgetDim", "widgetDimAmt", "widgetHalo", "widgetReadability", "wpSource", "wpCat", "wpQuery", "wpEvery",
                "wpBootNew"],
        "hy": [],
    },
    "widgets": {
        "top": [],
        "opt": ["deskWidgets", "deskWidgetsOn", "deskStyles", "lockDeskWidgets", "lockDeskWidgetsOn", "lockWidgets"],
        "hy": [],
    },
    "colours": {
        "top": ["theme", "themeTouched", "glassShift", "colorBoost"],
        "opt": ["accentMode", "accentBorder", "surface", "themeAuto", "todOn", "todStrength", "settingsGlass", "boxShadow"],
        "hy": [],
    },
    "bar": {
        "top": ["barPadding"],
        "opt": ["barStyle", "barLayout", "dashStrip", "launcherStyle", "utilStyle", "utilWords",
                "keysStyle", "notifStyle", "notifLayout", "notifIcon", "notifSpot", "notchAccent", "notchSpecialsSide",
                "islBat", "islBatPct", "islBtMode", "islCaffeine", "islCombo", "islSpacing", "islSpecials", "islTime", "islViz",
                "islWifi", "islWifiStyle", "islWs", "islWsLook", "islWsMin", "clockAlign", "clockNudge", "clockDate",
                "clockSeconds", "hideHints"],
        "hy": [],
    },
    "effects": {
        "top": ["motion", "rounding", "gaps", "blur", "shadows", "hyprAnim", "hyprTouched", "profileStars"],
        "opt": ["stars", "starsBar", "starsLock", "starsCalendar", "starsCheatsheet", "starsNotifs", "starsPower", "starsTerm",
                "dialogStarStyle", "jelly", "jellyAmt", "frame", "frameR", "frameW", "splash", "splashDim", "splashLock",
                "splashSound", "splashStart", "splashAwayMin", "lockBg", "lockBlur", "lockTint", "lockMode", "lockPower",
                "lockSwitch", "treeConst", "treeConstCorner", "treeConstSize", "treeDots", "termDrift", "termMode"],
        "hy": ["blurPasses", "blurSize", "borderSize", "dimInactive", "dimStrength", "inactiveOpacity"],
    },
}
PART_ORDER = ["wallpaper", "widgets", "colours", "bar", "effects"]
PART_LABELS = {"wallpaper": "Wallpaper", "widgets": "Widgets", "colours": "Colours", "bar": "Bar & panels", "effects": "Effects"}


def keys_for(parts):
    out = {"top": [], "opt": [], "hy": []}
    for p in parts:
        for sec in out:
            for k in PARTS[p][sec]:
                if k not in out[sec]:
                    out[sec].append(k)
    return out


def parse_parts(text):
    """'all' / '' = every part. A bad name is an error (None), never silently ignored."""
    if text is None or text.strip() in ("", "all"):
        return list(PART_ORDER)
    parts = []
    for p in re.split(r"[,\s]+", text.strip().lower()):
        if not p:
            continue
        if p == "colors":
            p = "colours"
        if p not in PARTS:
            return None
        if p not in parts:
            parts.append(p)
    return parts or list(PART_ORDER)


# ------------------------------------------------------------------------------------------------ names and folders
def slug(name):
    s = re.sub(r"[^a-z0-9]+", "-", name.strip().lower()).strip("-")
    return s[:48]


def look_dir(name):
    return os.path.join(LOOKS, name)


def valid_name(name):
    return bool(name) and name == slug(name) and not name.startswith(".")


def read_look(name):
    d = fx.read_json(os.path.join(look_dir(name), "look.json"))
    return d if isinstance(d, dict) and isinstance(d.get("values"), dict) else None


def look_info(d):
    """A short line for the Wardrobe card: the theme, the bar style and how many desktop widgets the look holds (only what it has)."""
    vals = d.get("values") or {}
    top = vals.get("top") or {}
    opt = vals.get("opt") or {}
    bits = []
    th = top.get("theme")
    if isinstance(th, str) and th:
        bits.append(th.replace("-", " ").replace("_", " ").capitalize())
    bs = opt.get("barStyle")
    if isinstance(bs, str) and bs:
        bits.append(bs.capitalize() + " bar")
    dw = opt.get("deskWidgets")
    if isinstance(dw, list) and dw:
        bits.append("%d widget%s" % (len(dw), "" if len(dw) == 1 else "s"))
    return " \u00b7 ".join(bits)


def all_looks():
    """[{id, name, parts, saved, wallpaper}] for every saved look, newest first."""
    out = []
    try:
        names = sorted(os.listdir(LOOKS))
    except OSError:
        return out
    for n in names:
        if n.startswith("."):
            continue
        d = read_look(n)
        if d is None:
            continue
        wp = d.get("wallpaper") or {}
        pic = os.path.join(look_dir(n), wp["file"]) if wp.get("file") else (wp.get("path") or "")
        out.append({"id": n, "name": d.get("name") or n, "parts": d.get("parts") or [], "saved": d.get("saved") or 0,
                    "wallpaper": pic if pic and os.path.exists(pic) else "", "info": look_info(d)})
    out.sort(key=lambda x: x["saved"], reverse=True)
    return out


def current_name():
    try:
        with open(CURRENT_FILE, "r", encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


def set_current(name):
    try:
        os.makedirs(STATE, exist_ok=True)
        with open(CURRENT_FILE, "w", encoding="utf-8") as f:
            f.write(name + "\n")
    except OSError:
        pass


# ------------------------------------------------------------------------------------------------ the wallpaper
def current_wallpaper():
    try:
        with open(WALLPAPER_STATE, "r", encoding="utf-8") as f:
            lines = f.read().splitlines()
        p = lines[1].strip() if len(lines) > 1 else ""
        return p if p and os.path.isfile(p) else ""
    except OSError:
        return ""


def keep_wallpaper(dest_dir, path):
    """Copy the picture into the look. Returns {file} (copied), {path} (too big, referenced) or {} (none)."""
    if not path:
        return {}
    ext = os.path.splitext(path)[1].lower()
    if ext not in IMG_EXT:
        return {"path": path}
    try:
        if os.path.getsize(path) > MAX_WALLPAPER:
            return {"path": path}
        name = "wallpaper" + ext
        target = os.path.join(dest_dir, name)
        # wearing a look makes ITS saved copy the current wallpaper: updating that look must keep the file, not delete the source it is about to copy
        if os.path.exists(target) and os.path.samefile(path, target):
            return {"file": name, "from": path}
        tmp = target + ".new"
        shutil.copy2(path, tmp)                      # copy first, then clear the old picture, so a failed copy never loses the look's preview
        for old in os.listdir(dest_dir):
            if old.startswith("wallpaper.") and not old.endswith(".new"):
                os.remove(os.path.join(dest_dir, old))
        os.replace(tmp, target)
        return {"file": name, "from": path}
    except OSError:
        old_file = [f for f in os.listdir(dest_dir) if f.startswith("wallpaper.")] if os.path.isdir(dest_dir) else []
        return {"file": old_file[0]} if old_file else {"path": path}


def wallpaper_of(name, d):
    wp = d.get("wallpaper") or {}
    if wp.get("file"):
        p = os.path.join(look_dir(name), wp["file"])
        if os.path.isfile(p):
            return p
    for p in (wp.get("path"), wp.get("from")):
        if p and os.path.isfile(p):
            return p
    return ""


def remember_wallpaper(path):
    """Write the picture into the wallpaper state file (what a freshly started island reads). True when it was written."""
    script = os.path.join(fx.ISLAND_DIR, "scripts", "wallpaper.sh")
    if not os.path.exists(script):
        return False
    ok, _ = fx.run(["bash", script, "set", path], 8)
    return ok


def set_wallpaper(path, reload, waited=False):
    """Show this picture now (the running island also makes the palette).
    The state file is written FIRST: an island that is restarting (a look that removes a setting restarts it) reads it when it
    comes up, and the live call below may land on the old, dying island. So the live call is repeated for up to ~12 s until an
    island answers (the one that just restarted), and whichever island is up at the end shows the picture."""
    ok = remember_wallpaper(path)
    if not (reload and fx.island_running() or waited):
        return ok
    qs = shutil.which("quickshell") or shutil.which("qs")
    if not qs:
        return ok
    tries = 12 if waited else 3
    for i in range(tries):
        shown, _ = fx.run([qs, "ipc", "-p", fx.ISLAND_DIR, "call", "wallpaper", "set", path], 8)
        if shown:
            return True
        time.sleep(1)
    return ok


# ------------------------------------------------------------------------------------------------ save / apply
def capture(parts):
    s = fx.load_settings()
    snap = fx.snapshot(s, keys_for(parts))
    look = {"version": 1, "parts": parts, "values": snap["values"], "absent": snap["absent"], "saved": int(time.time())}
    return look


def save(name_in, parts, quiet=False):
    name = slug(name_in)
    if not valid_name(name):
        fx.err("give the look a name (letters and numbers)")
        return 2
    for other in (os.listdir(LOOKS) if os.path.isdir(LOOKS) else []):        # updating a look by its shown name: write into ITS folder, not a second one
        old = read_look(other) if not other.startswith(".") else None
        if old and (old.get("name") or "").strip() == name_in.strip():
            name = other
            break
    d = look_dir(name)
    os.makedirs(d, exist_ok=True)
    look = capture(parts)
    look["name"] = name_in.strip()
    if "wallpaper" in parts:
        look["wallpaper"] = keep_wallpaper(d, current_wallpaper())
    else:
        for old in os.listdir(d):
            if old.startswith("wallpaper."):
                os.remove(os.path.join(d, old))
    fx.write_json(os.path.join(d, "look.json"), look, pretty=True)
    set_current(name)
    if not quiet:
        fx.say("saved the look '%s' (%s)" % (look["name"], ", ".join(PART_LABELS[p] for p in parts)))
    return 0


def apply_look(name, parts_in, reload, remember=True):
    d = read_look(name)
    if d is None:
        fx.err("no look called '%s'  (halcyon look list)" % name)
        return 3
    have = [p for p in (d.get("parts") or []) if p in PARTS]
    parts = [p for p in (parts_in or have) if p in have]
    if not parts:
        fx.err("that look does not hold those parts (it holds: %s)" % ", ".join(have))
        return 2
    if remember and name != BEFORE:
        # the way it looks now, so `halcyon look undo` can bring it back (all parts the look touches)
        bd = look_dir(BEFORE)
        os.makedirs(bd, exist_ok=True)
        prev = capture(parts)
        prev["name"] = "Before the last change"
        prev["wallpaper"] = keep_wallpaper(bd, current_wallpaper()) if "wallpaper" in parts else {}
        fx.write_json(os.path.join(bd, "look.json"), prev, pretty=True)
    s = fx.load_settings()
    removed = 0
    for sec in ("top", "opt", "hy"):
        dst = fx.section(s, sec)
        want = keys_for(parts)[sec]
        vals = (d.get("values") or {}).get(sec) or {}
        for k in want:
            if k in vals:
                dst[k] = vals[k]
            elif k in ((d.get("absent") or {}).get(sec) or []) and k in dst:
                dst.pop(k, None)             # the look was saved without it: it is off / default again
                removed += 1
    if "colours" in parts or "effects" in parts:
        # the island only pushes colours to the other apps and Hyprland when it knows they were chosen by hand
        s["themeTouched"] = True if "colours" in parts else s.get("themeTouched", False)
        s["hyprTouched"] = True if "effects" in parts else s.get("hyprTouched", False)
    fx.write_json(fx.SETTINGS, s)
    pic = wallpaper_of(name, d) if "wallpaper" in parts else ""
    if pic:
        remember_wallpaper(pic)               # before any restart, so a new island starts on this picture
    msg = ""
    if reload:
        # a key that was taken away is only forgotten by a fresh island; otherwise reading the file again is enough
        msg = fx.reload_hard() if removed else fx.reload_soft()
    wp_done = None
    if pic:
        wp_done = set_wallpaper(pic, reload, waited=bool(reload and removed))
    if name != BEFORE:
        set_current(name)
    fx.say("look '%s' is on (%s)%s" % (d.get("name") or name, ", ".join(PART_LABELS[p] for p in parts),
                                       "" if not msg else ": " + msg))
    if wp_done is False:
        fx.say("note: the wallpaper picture could not be set (the file is missing); everything else was applied")
    return 0


def undo(reload):
    if read_look(BEFORE) is None:
        fx.err("nothing to go back to yet")
        return 3
    rc = apply_look(BEFORE, None, reload, remember=False)
    if rc == 0:
        set_current("")
    return rc


# ------------------------------------------------------------------------------------------------ other commands
def cmd_list(as_json):
    looks = all_looks()
    cur = current_name()
    if as_json:
        print(json.dumps({"current": cur, "looks": looks, "hasUndo": read_look(BEFORE) is not None,
                          "parts": [[p, PART_LABELS[p]] for p in PART_ORDER]}, ensure_ascii=False))
        return 0
    if not looks:
        fx.say("no saved looks yet.  halcyon look save \"My look\"")
        return 0
    for l in looks:
        fx.say("%s %-24s %s" % ("*" if l["id"] == cur else " ", l["name"], ", ".join(l["parts"])))
    return 0


def cmd_show(name, as_json):
    d = read_look(name)
    if d is None:
        fx.err("no look called '%s'" % name)
        return 3
    if as_json:
        print(json.dumps(d, ensure_ascii=False))
        return 0
    fx.say("%s  (saved %s)" % (d.get("name") or name, time.strftime("%Y-%m-%d %H:%M", time.localtime(d.get("saved") or 0))))
    for p in d.get("parts") or []:
        vals = d["values"]
        n = sum(1 for sec in ("top", "opt", "hy") for k in vals.get(sec, {}) if k in set(PARTS.get(p, {}).get(sec, [])))
        fx.say("  %-14s %d settings%s" % (PART_LABELS.get(p, p), n, "  + picture" if p == "wallpaper" and d.get("wallpaper") else ""))
    return 0


def cmd_delete(name):
    # any look folder the Wardrobe lists can go, whatever it is called (hand-made or older folders need not match slug())
    if not name or name != os.path.basename(name) or name.startswith(".") or read_look(name) is None:
        fx.err("no look called '%s'" % name)
        return 3
    shutil.rmtree(look_dir(name), ignore_errors=True)
    if current_name() == name:
        set_current("")
    fx.say("deleted the look '%s'" % name)
    return 0


def cmd_rename(old, new):
    d = read_look(old)
    if d is None:
        fx.err("no look called '%s'" % old)
        return 3
    nid = slug(new)
    if not valid_name(nid):
        fx.err("give the look a new name (letters and numbers)")
        return 2
    if nid != old and os.path.exists(look_dir(nid)):
        fx.err("there is already a look called '%s'" % new)
        return 2
    if nid != old:
        os.rename(look_dir(old), look_dir(nid))
    d["name"] = new.strip()
    fx.write_json(os.path.join(look_dir(nid), "look.json"), d, pretty=True)
    if current_name() == old:
        set_current(nid)
    fx.say("renamed to '%s'" % d["name"])
    return 0


def cmd_export(name, out):
    d = read_look(name)
    if d is None:
        fx.err("no look called '%s'" % name)
        return 3
    out = out or os.path.join(os.path.expanduser("~"), name + ".halcyon-look.tar.gz")
    try:
        os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
        with tarfile.open(out, "w:gz") as tar:
            for fn in sorted(os.listdir(look_dir(name))):
                if fn == "look.json" or fn.startswith("wallpaper."):
                    tar.add(os.path.join(look_dir(name), fn), arcname=fn)
        os.chmod(out, 0o600)
    except (OSError, tarfile.TarError) as e:
        fx.err("could not write %s: %s" % (out, e))
        return 1
    fx.say("exported to " + out)
    return 0


def cmd_import(path, new_name):
    """Only look.json and one wallpaper.<picture> are accepted, as plain files, and every setting must be a known look key."""
    try:
        tar = tarfile.open(path, "r:gz")
    except (OSError, tarfile.TarError):
        fx.err("not a readable look file: " + path)
        return 1
    with tar:
        members = tar.getmembers()
        for m in members:
            ok_name = m.name == "look.json" or (m.name.startswith("wallpaper.") and m.name.lower().endswith(IMG_EXT) and "/" not in m.name)
            if not m.isfile() or not ok_name or m.size > MAX_WALLPAPER:
                fx.err("refused (not a Halcyon look file): " + m.name)
                return 1
        names = [m.name for m in members]
        if "look.json" not in names:
            fx.err("refused: look.json is missing")
            return 1
        try:
            d = json.loads(tar.extractfile("look.json").read().decode("utf-8"))
        except (ValueError, OSError, KeyError):
            fx.err("refused: look.json is not readable")
            return 1
        if not isinstance(d, dict) or not isinstance(d.get("values"), dict):
            fx.err("refused: that is not a look")
            return 1
        parts = [p for p in (d.get("parts") or []) if p in PARTS]
        allowed = keys_for(parts)
        clean = {"top": {}, "opt": {}, "hy": {}}
        for sec in clean:
            for k, v in (d["values"].get(sec) or {}).items():
                if k in allowed[sec]:
                    clean[sec][k] = v           # a setting that is not a look key (idle timers, AI, keys ...) is dropped
        nm = (new_name or d.get("name") or os.path.basename(path).split(".")[0]).strip()
        nid = slug(nm)
        if not valid_name(nid):
            fx.err("the look needs a name:  --name \"My look\"")
            return 2
        base, i = nid, 2
        while os.path.exists(look_dir(nid)):
            nid = "%s-%d" % (base, i)
            i += 1
        dest = look_dir(nid)
        os.makedirs(dest)
        for m in members:
            if m.name.startswith("wallpaper."):
                with open(os.path.join(dest, m.name), "wb") as f:
                    f.write(tar.extractfile(m).read())
        wp = {}
        for fn in os.listdir(dest):
            if fn.startswith("wallpaper."):
                wp = {"file": fn}
    out = {"version": 1, "name": nm if nid == base else "%s %d" % (nm, int(nid.rsplit("-", 1)[1])), "parts": parts,
           "values": clean, "absent": {"top": [], "opt": [], "hy": []}, "saved": int(time.time()), "wallpaper": wp}
    fx.write_json(os.path.join(dest, "look.json"), out, pretty=True)
    fx.say("added the look '%s'  (halcyon look apply %s)" % (out["name"], nid))
    return 0


# ------------------------------------------------------------------------------------------------ entry
def main(argv):
    flags = [a for a in argv if a.startswith("--")]
    args, parts_text, new_name, skip = [], None, None, False
    for i, a in enumerate(argv):
        if skip:
            skip = False
            continue
        if a in ("--parts", "--name") and i + 1 < len(argv):
            if a == "--parts":
                parts_text = argv[i + 1]
            else:
                new_name = argv[i + 1]
            skip = True
        elif a.startswith("--parts="):
            parts_text = a.split("=", 1)[1]
        elif a.startswith("--name="):
            new_name = a.split("=", 1)[1]
        elif not a.startswith("--"):
            args.append(a)
    reload = "--no-reload" not in flags
    if not args or "--help" in flags or args[0] in ("-h", "help"):
        print(__doc__.strip())
        return 0
    cmd, rest = args[0], args[1:]
    as_json = "--json" in flags
    if cmd == "list":
        return cmd_list(as_json)
    if cmd == "current":
        fx.say(current_name())
        return 0
    if cmd == "undo":
        return undo(reload)
    parts = parse_parts(parts_text)
    if parts is None:
        fx.err("parts are: all, " + ", ".join(PART_ORDER))
        return 2
    if cmd in ("save", "apply", "show", "delete", "rename", "export", "import") and not rest:
        fx.err("usage: halcyon look %s %s" % (cmd, "FILE" if cmd == "import" else "NAME"))
        return 2
    if cmd == "save":
        return save(" ".join(rest), parts)
    if cmd == "apply":
        name = slug(" ".join(rest))
        return apply_look(name, parse_parts(parts_text) if parts_text else None, reload)
    if cmd == "show":
        return cmd_show(slug(" ".join(rest)), as_json)
    if cmd == "delete":
        raw = " ".join(rest)
        return cmd_delete(raw if os.path.isdir(look_dir(raw)) else slug(raw))
    if cmd == "rename":
        if len(rest) < 2:
            fx.err("usage: halcyon look rename OLD NEW")
            return 2
        return cmd_rename(slug(rest[0]), " ".join(rest[1:]))
    if cmd == "export":
        return cmd_export(slug(rest[0]), rest[1] if len(rest) > 1 else None)
    if cmd == "import":
        return cmd_import(rest[0], new_name)
    fx.err("unknown look command '%s'  (halcyon look --help)" % cmd)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
