#!/usr/bin/env python3
"""halcyon-shot.py: the screenshot panel's engine (Super + Shift + S, >screenshot in the launcher, `halcyon screenshot`).

  halcyon-shot.py panel               what Super + Shift + S runs: freeze the screen (wayfreeze), then open the panel; the panel arms the
                                      default capture at once (Region unless you changed it) and picks the area itself (ShotMenu.qml)
  halcyon-shot.py grab ACTION -g "x,y WxH" | -o OUTPUT
                                      take a picture of that rectangle (or that whole screen) now; the panel calls this once it has the area
  halcyon-shot.py boxes               the windows you can see now as JSON, topmost first, for the panel's Window mode
  halcyon-shot.py window-geom         click a window, print its rectangle (for scripts/screen-record.sh window)
  halcyon-shot.py freeze | unfreeze   freeze the screen / let it go (the panel lets it go when it closes without a capture)
  halcyon-shot.py region [ACTION]     drag a rectangle (the screen freezes first when wayfreeze is installed)
  halcyon-shot.py window [ACTION]     click a window (any you can see now, on every screen)
  halcyon-shot.py full   [ACTION]     the whole screen the pointer / focus is on
  halcyon-shot.py conf                one line of JSON for the panel: {"action", "dir", "has": {...}}
  halcyon-shot.py set action ACTION   remember the choice the panel opens with
  halcyon-shot.py set start START     which capture the panel has armed when Super + Shift + S opens it: region | window | full
                                      (set from the panel itself, "Start with"; "panel" is an old value and means region)

ACTION is  copy  (clipboard only, no file)  |  save  (file only)  |  both  (file and clipboard, the panel's first choice)
        |  text  (read the words in the picture with tesseract, offline, and put the TEXT on the clipboard; no picture is kept).
Without one, the remembered choice is used (state/shot.json, "both" at first).

Files go to ~/Pictures/Screenshots/<seconds>.png, the same place and name as the existing shortcuts. This is a one-shot command:
it starts nothing that stays, and cancelling the selection (Esc) leaves no file, no clipboard change and no notification.
Print and Super + Shift + Print are not touched.

The freeze: wayfreeze shows a still picture of every screen, so a menu, a tooltip or a hover that disappears the moment the pointer
moves (or the panel takes the focus) is still there to capture. `panel` starts it BEFORE the panel opens, and it stays until the capture
is taken or cancelled. Its pid is in state/shot-freeze.pid, and it ends by itself after FREEZE_MAX seconds, so a screen can never stay
frozen. Without wayfreeze nothing freezes and everything else works as before.
Exit status: 0 done or cancelled, 1 a tool is missing or the capture failed, 2 usage.
"""
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
STATE = os.environ.get("HALCYON_STATE") or os.path.join(HOME, ".local", "state", "island")
CONF = os.path.join(STATE, "shot.json")
OUT_DIR = os.environ.get("HALCYON_SHOT_DIR") or os.path.join(HOME, "Pictures", "Screenshots")
ACTIONS = ("copy", "save", "both", "text")
MODES = ("region", "window", "full")
STARTS = MODES
HINT = "string:x-canonical-private-synchronous:screenshot"


def have(c):
    return shutil.which(c) is not None


def read_conf():
    try:
        with open(CONF, encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def saved_action():
    a = read_conf().get("action")
    return a if a in ACTIONS else "both"


def saved_start():
    a = read_conf().get("start")
    return a if a in STARTS else "region"           # an old "panel" (the menu was the default) is Region now


def write_conf(d):
    try:
        os.makedirs(STATE, exist_ok=True)
        tmp = CONF + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(d, f)
        os.replace(tmp, CONF)
        return True
    except OSError:
        return False


def notify(body, icon=None, title="Screenshot"):
    if not have("notify-send"):
        return
    cmd = ["notify-send", "-a", "Halcyon", title, body, "-h", HINT]
    if icon and os.path.exists(icon):
        cmd += ["-i", icon]
    try:
        subprocess.run(cmd, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        pass


def hypr_json(what):
    if not have("hyprctl"):
        return None
    try:
        r = subprocess.run(["hyprctl", what, "-j"], capture_output=True, timeout=5)
        return json.loads(r.stdout.decode("utf-8", "replace")) if r.returncode == 0 else None
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def window_boxes():
    """slurp input lines 'x,y WxH label' for every window you can see now (the visible workspace of each screen, and a shown
    special workspace)."""
    clients = hypr_json("clients")
    mons = hypr_json("monitors") or []
    if not isinstance(clients, list):
        return []
    visible = set()
    for m in mons if isinstance(mons, list) else []:
        try:
            visible.add(int((m.get("activeWorkspace") or {}).get("id")))
        except (TypeError, ValueError):
            pass
        try:
            sp = int((m.get("specialWorkspace") or {}).get("id") or 0)
            if sp:
                visible.add(sp)
        except (TypeError, ValueError):
            pass
    out = []
    for c in clients:
        try:
            if c.get("mapped") is False or c.get("hidden"):
                continue
            if visible and int((c.get("workspace") or {}).get("id")) not in visible:
                continue
            x, y = (int(v) for v in c["at"])
            w, h = (int(v) for v in c["size"])
        except (KeyError, TypeError, ValueError):
            continue
        if w <= 0 or h <= 0:
            continue
        label = " ".join(("%s %s" % (c.get("class") or "", c.get("title") or "")).split())[:60]
        out.append("%d,%d %dx%d %s" % (x, y, w, h, label))
    return out


def focused_output():
    mons = hypr_json("monitors")
    if isinstance(mons, list):
        for m in mons:
            if m.get("focused") and m.get("name"):
                return str(m["name"])
    return None


def pick(cmd, stdin_text=None):
    """run slurp; '' when the selection was cancelled."""
    try:
        r = subprocess.run(cmd, input=stdin_text.encode() if stdin_text is not None else None, capture_output=True, timeout=120)
    except (OSError, subprocess.SubprocessError):
        return ""
    return r.stdout.decode("utf-8", "replace").strip() if r.returncode == 0 else ""


FREEZE_PID = os.path.join(STATE, "shot-freeze.pid")
FREEZE_MAX = 120          # seconds: wayfreeze is stopped by `timeout` after this, whatever else goes wrong


def _alive(pid):
    """pid is a running wayfreeze (or the `timeout` that wraps it), not a zombie and not a reused number."""
    try:
        with open("/proc/%d/stat" % pid, "rb") as f:
            state = f.read().rsplit(b")", 1)[1].split()[0]
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            cmd = f.read()
    except (OSError, IndexError):
        return False
    return state != b"Z" and b"wayfreeze" in cmd


def frozen_pid():
    try:
        with open(FREEZE_PID, encoding="utf-8") as f:
            pid = int(f.read().strip())
    except (OSError, ValueError):
        return None
    return pid if _alive(pid) else None


def start_freeze():
    """Freeze the screen (once: an already frozen screen stays as it is). True when it is frozen afterwards."""
    if frozen_pid() is not None:
        return True
    if not have("wayfreeze"):
        return False
    cmd = ["wayfreeze"]
    if have("timeout"):
        cmd = ["timeout", str(FREEZE_MAX)] + cmd
    try:
        p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL,
                             start_new_session=True)     # its own session: it outlives this command, the panel / capture ends it
        os.makedirs(STATE, exist_ok=True)
        with open(FREEZE_PID, "w", encoding="utf-8") as f:
            f.write(str(p.pid))
        time.sleep(0.2)                                  # let it take its picture before anything is drawn
        return True
    except OSError:
        return False


def stop_freeze():
    pid = frozen_pid()
    try:
        os.remove(FREEZE_PID)
    except OSError:
        pass
    if pid is None:
        return
    try:
        os.kill(pid, signal.SIGTERM)
    except OSError:
        pass


def open_panel():
    """Super + Shift + S: freeze first, then the panel, which has the default capture armed at once (a second press closes it, and the
    panel lets the freeze go). With no panel running (the island is down) the default capture is done the old way, with slurp."""
    was = frozen_pid() is not None
    if not was:
        start_freeze()
    ipc = ["quickshell", "ipc", "-p", os.path.join(HOME, ".config", "Halcyon", "quickshell", "island"), "call", "island", "screenshot"]
    try:
        ok = subprocess.run(ipc, timeout=10, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    except (OSError, subprocess.SubprocessError):
        ok = False
    if ok:
        return 0
    start = saved_start()
    if have("grim") and (start == "full" or have("slurp")):
        return shoot(start, saved_action())              # no panel to pick with: the same default, picked with slurp
    stop_freeze()                                        # nothing to pick with: never leave the screen frozen
    notify("The screenshot panel is not running")
    return 1


def new_path():
    os.makedirs(OUT_DIR, exist_ok=True)
    base = str(int(time.time()))
    p = os.path.join(OUT_DIR, base + ".png")
    n = 1
    while os.path.exists(p):          # two shots in one second must not overwrite each other
        p = os.path.join(OUT_DIR, "%s-%d.png" % (base, n))
        n += 1
    return p


def to_clipboard(data):
    p = subprocess.Popen(["wl-copy", "--type", "image/png"], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    p.stdin.write(data)
    p.stdin.close()
    return p.wait(timeout=10) == 0


def ocr_langs(exe="tesseract"):
    """Every installed tesseract language, English first ("eng+hin+kan"). HALCYON_OCR_LANG overrides."""
    try:
        o = subprocess.run([exe, "--list-langs"], capture_output=True, timeout=10).stdout.decode("utf-8", "replace")
    except (OSError, subprocess.SubprocessError):
        return "eng"
    found = [l.strip() for l in o.splitlines()[1:] if l.strip() and l.strip() not in ("osd", "equ")]
    found.sort(key=lambda l: l != "eng")
    return "+".join(found) or "eng"


def ocr_to_clipboard(png):
    """Action "text": the words in the picture go on the clipboard (tesseract, offline; it copies what is there, nothing is invented)."""
    lang = os.environ.get("HALCYON_OCR_LANG") or ocr_langs()
    try:
        t = subprocess.run(["tesseract", "stdin", "stdout", "-l", lang], input=png, capture_output=True, timeout=90)
    except (OSError, subprocess.SubprocessError):
        notify("Reading the text failed")
        return 1
    text = t.stdout.decode("utf-8", "replace").strip()
    if not text:
        if t.returncode != 0:
            notify("Reading the text failed (is the language data installed? tesseract-data-<language>)")
            return 1
        notify("No text found in the picture")
        return 0
    try:
        ok = subprocess.run(["wl-copy"], input=text.encode("utf-8"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10).returncode == 0
    except (OSError, subprocess.SubprocessError):
        ok = False
    # the clipboard history's sparkle (or `halcyon ai clip summarise`) can summarise / rewrite what was read
    notify(("Text copied (%d characters). Clipboard history > ✦ summarises it" % len(text)) if ok else "Could not copy the text")
    return 0 if ok else 1


def shoot(mode, action):
    """One capture. However it ends (done, cancelled, a tool missing), a freeze the panel started is let go."""
    try:
        return _shoot(mode, action)
    finally:
        stop_freeze()


def _shoot(mode, action):
    if action not in ACTIONS:
        print("halcyon-shot: action must be copy, save, both or text", file=sys.stderr)
        return 2
    missing = [c for c in (["grim"] + (["slurp"] if mode != "full" else []) + (["wl-copy"] if action != "save" else []) + (["tesseract"] if action == "text" else [])) if not have(c)]
    if missing:
        msg = "needs " + ", ".join(missing)
        print("halcyon-shot: " + msg, file=sys.stderr)
        notify("Cannot capture: " + msg)
        return 1

    boxes = []
    if mode == "window":
        boxes = window_boxes()
        if not boxes:
            notify("No window to pick here")
            return 0
    # the screen may already be frozen (Super + Shift + S does that before the panel opens, so the picture is of the moment you
    # pressed the keys); Full screen then captures that frozen picture too. Region / Window freeze it here if it is not yet.
    if mode in ("region", "window"):
        start_freeze()
    try:
        grim = ["grim"]
        if mode == "region":
            geom = pick(["slurp", "-d"])
            if not geom:
                return 0                                   # cancelled: nothing happens
            grim += ["-g", geom]
        elif mode == "window":
            geom = pick(["slurp", "-r"], "\n".join(boxes) + "\n")
            if not geom:
                return 0
            grim += ["-g", geom]
        else:
            out = focused_output()
            if out:
                grim += ["-o", out]

        return take(grim, action)
    finally:
        stop_freeze()


def take(grim, action):
    """grim (with its -g / -o already in the list) -> file and / or clipboard and / or text, then a notification. The freeze is let go
    as soon as the picture exists."""
    path = None
    if action in ("save", "both"):
        try:
            path = new_path()
        except OSError:
            notify("Cannot write to " + OUT_DIR.replace(HOME, "~"))
            print("halcyon-shot: cannot write to " + OUT_DIR, file=sys.stderr)
            return 1
    try:
        r = subprocess.run(grim + [path if path else "-"], capture_output=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        r = None
    if r is None or r.returncode != 0:
        if path and os.path.exists(path) and os.path.getsize(path) == 0:
            os.remove(path)                            # no empty file left behind
        notify("The capture failed")
        return 1
    stop_freeze()

    if action == "text":
        return ocr_to_clipboard(r.stdout)

    if path:
        try:
            with open(path, "rb") as f:
                data = f.read()
        except OSError:
            data = b""
    else:
        data = r.stdout
    copied = False
    if action != "save":
        try:
            copied = bool(data) and to_clipboard(data)
        except (OSError, subprocess.SubprocessError):
            copied = False
    if action == "save":
        notify("Saved to " + path.replace(HOME, "~"), path)
    elif action == "copy":
        notify("Copied" if copied else "Could not copy it", None)
        return 0 if copied else 1
    else:
        notify("Saved and copied" if copied else "Saved (could not copy)", path)
    return 0


GEOM_RE = re.compile(r"^-?\d+,-?\d+ \d+x\d+$")
OUT_RE = re.compile(r"^[A-Za-z0-9_.:+-]{1,40}$")


def grab(action, args):
    """The panel picked the area itself: take it now. args is  -g "x,y WxH"  or  -o OUTPUT  (checked, nothing else gets to grim).
    However it ends, the freeze is let go."""
    try:
        if action not in ACTIONS:
            print("halcyon-shot: action must be copy, save, both or text", file=sys.stderr)
            return 2
        if len(args) != 2 or (args[0] == "-g" and not GEOM_RE.match(args[1])) or (args[0] == "-o" and not OUT_RE.match(args[1])) or args[0] not in ("-g", "-o"):
            print('halcyon-shot: grab ACTION -g "x,y WxH" | -o OUTPUT', file=sys.stderr)
            return 2
        missing = [c for c in (["grim"] + (["wl-copy"] if action != "save" else []) + (["tesseract"] if action == "text" else [])) if not have(c)]
        if missing:
            msg = "needs " + ", ".join(missing)
            print("halcyon-shot: " + msg, file=sys.stderr)
            notify("Cannot capture: " + msg)
            return 1
        if args[0] == "-g":
            w, h = (int(v) for v in args[1].split(" ")[1].split("x"))
            if w < 1 or h < 1:
                return 0
        return take(["grim"] + list(args), action)
    finally:
        stop_freeze()


def boxes_json():
    """The windows you can see now, topmost first, for the panel's Window mode: [{x, y, w, h, label}] in the layout's own numbers
    (the ones grim -g takes). Floating windows are above tiled ones, and a window you used more recently is above an older one."""
    clients = hypr_json("clients")
    mons = hypr_json("monitors") or []
    if not isinstance(clients, list):
        return []
    visible = set()
    for m in mons if isinstance(mons, list) else []:
        for key in ("activeWorkspace", "specialWorkspace"):
            try:
                i = int((m.get(key) or {}).get("id") or 0)
            except (TypeError, ValueError):
                i = 0
            if i:
                visible.add(i)
    out = []
    for c in clients:
        try:
            if c.get("mapped") is False or c.get("hidden"):
                continue
            if visible and int((c.get("workspace") or {}).get("id")) not in visible:
                continue
            x, y = (int(v) for v in c["at"])
            w, h = (int(v) for v in c["size"])
        except (KeyError, TypeError, ValueError):
            continue
        if w <= 0 or h <= 0:
            continue
        try:
            focus = int(c.get("focusHistoryID"))
        except (TypeError, ValueError):
            focus = 999
        label = " ".join(((c.get("class") or "") + " " + (c.get("title") or "")).split())[:60]
        out.append((0 if c.get("floating") else 1, focus, {"x": x, "y": y, "w": w, "h": h, "label": label}))
    out.sort(key=lambda t: (t[0], t[1]))
    return [t[2] for t in out]


def window_geom():
    """Click a window (any you can see now, on every screen) and print its rectangle, 'x,y WxH', the form wf-recorder and slurp use.
    Prints nothing when the pick was cancelled. Used by screen-record.sh window; no picture is taken here."""
    if not have("slurp"):
        print("halcyon-shot: needs slurp", file=sys.stderr)
        notify("Cannot pick a window: slurp is not installed", title="Window recording")
        return 1
    boxes = window_boxes()
    if not boxes:
        notify("No window to pick here", title="Window recording")
        return 0
    start_freeze()                                       # the picture stands still while you choose (when wayfreeze is installed)
    try:
        geom = pick(["slurp", "-r"], "\n".join(boxes) + "\n")
    finally:
        stop_freeze()                                    # gone before the recording starts, so it is not in the video
    if geom:
        print(geom)
    return 0


def main(argv):
    a = argv[1:]
    if not a:
        a = ["conf"]
    c = a[0]
    if c == "conf":
        print(json.dumps({
            "action": saved_action(),
            "start": saved_start(),
            "dir": OUT_DIR,
            "has": {t: have(t) for t in ("grim", "slurp", "wl-copy", "wayfreeze", "hyprctl", "tesseract")},
        }))
        return 0
    if c == "set":
        if len(a) == 3 and a[1] in ("action", "start") and a[2] in (ACTIONS if a[1] == "action" else STARTS):
            d = read_conf()
            d[a[1]] = a[2]
            return 0 if write_conf(d) else 1
        print("usage: halcyon-shot.py set action copy|save|both|text | set start region|window|full", file=sys.stderr)
        return 2
    if c == "window-geom":
        return window_geom()
    if c == "grab":
        if len(a) < 3:
            print('usage: halcyon-shot.py grab ACTION -g "x,y WxH" | -o OUTPUT', file=sys.stderr)
            return 2
        return grab(a[1], a[2:])
    if c == "boxes":
        print(json.dumps(boxes_json()))
        return 0
    if c == "panel":
        return open_panel()
    if c == "freeze":
        return 0 if start_freeze() else 1
    if c == "unfreeze":
        stop_freeze()
        return 0
    if c in MODES:
        return shoot(c, a[1] if len(a) > 1 else saved_action())
    print("usage: halcyon-shot.py panel | grab ACTION -g GEOM | boxes | window-geom | freeze | unfreeze | region|window|full [copy|save|both|text] | conf | set action copy|save|both|text | set start region|window|full", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
