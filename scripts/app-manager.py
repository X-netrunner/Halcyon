#!/usr/bin/env python3
"""App manager behind the launcher's app menu (right-click / Ctrl+K on an app) and its install mode (+name).

  app-manager.py actions <desktop-id>        JSON: what the app is (package, where from, running?) and the menu rows that fit it
  app-manager.py do <action> <desktop-id>    do one of those rows (most open a terminal, so sudo and pacman can ask their questions)
  app-manager.py search <text>               JSON: installable matches from the repos, the AUR (paru / yay, when there is one) and Flathub
  app-manager.py install <repo|aur|flatpak> <name>     install it in a terminal
  app-manager.py install-file <path>         a .pkg.tar.zst, an .AppImage or a .flatpakref / .flatpak file
  app-manager.py hide|unhide <desktop-id>    keep an app out of the launcher's list (still there after "."); ~/.config/Halcyon/launcher-hidden.txt

Nothing here runs a string through a shell: every name that comes from the launcher is checked against a short alphabet first,
and every command is an argument list. A file is only ever removed after the terminal asked you and you typed y.
"""
import configparser
import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
STATE = os.environ.get("HALCYON_STATE") or os.path.join(HOME, ".local/state/island")
HIDDEN = os.path.join(HOME, ".config/Halcyon/launcher-hidden.txt")
HERE = os.path.dirname(os.path.abspath(__file__))
APPS_SH = os.path.join(HERE, "apps.sh")
SELF = os.path.abspath(__file__)

NAME_OK = re.compile(r"^[A-Za-z0-9][A-Za-z0-9@._+-]*$")      # a desktop id, a package, a flatpak id
os.environ["PATH"] = os.pathsep.join([os.path.join(HOME, ".local/bin"), os.path.join(HOME, ".config/Halcyon/bin"),
                                      os.environ.get("PATH", "")])


def which(x):
    return shutil.which(x)


def out(argv, timeout=15):
    """stdout of a command, '' when it is missing, fails or is too slow."""
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
        return r.stdout if r.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        return ""


def detached(argv, env=None, cwd=None):
    try:
        subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True, env=env, cwd=cwd)
        return True
    except OSError:
        return False


def notify(title, body=""):
    if which("notify-send"):
        detached(["notify-send", "-a", "Halcyon", title, body])


def valid(x):
    return bool(x) and len(x) < 200 and bool(NAME_OK.match(x)) and ".." not in x


# ---------------------------------------------------------------- the desktop entry

def data_dirs():
    xh = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
    xd = (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    dirs = [xh] + [d for d in xd if d]
    dirs += [os.path.join(HOME, ".local/share/flatpak/exports/share"), "/var/lib/flatpak/exports/share"]
    seen, res = set(), []
    for d in dirs:
        a = os.path.join(d, "applications")
        if a not in seen and os.path.isdir(a):
            seen.add(a)
            res.append(a)
    return res


def find_desktop(did):
    did = did[:-8] if did.endswith(".desktop") else did
    for d in data_dirs():
        p = os.path.join(d, did + ".desktop")
        if os.path.isfile(p):
            return p
    for d in data_dirs():                           # an id for a file in a sub folder: "kde/x.desktop" is "kde-x"
        for root, _dirs, files in os.walk(d):
            for f in files:
                rel = os.path.relpath(os.path.join(root, f), d).replace(os.sep, "-")
                if rel == did + ".desktop":
                    return os.path.join(root, f)
    return ""


def read_desktop(path):
    cp = configparser.RawConfigParser(strict=False, interpolation=None)
    cp.optionxform = str
    try:
        cp.read(path, encoding="utf-8")
        sec = cp["Desktop Entry"]
    except (configparser.Error, KeyError, OSError, UnicodeDecodeError):
        return {}
    return {k: v for k, v in sec.items() if "[" not in k}      # no translated Name[xx]


def exec_argv(ent):
    """Exec= without the %u / %F field codes, as an argument list ([] when it cannot be read)."""
    e = ent.get("Exec", "")
    e = e.replace("%%", "\0")
    e = re.sub(r"%[fFuUdDnNickvm]", "", e).replace("\0", "%")
    try:
        return shlex.split(e)
    except ValueError:
        return []


def real_cmd(argv):
    """(binary, flatpak id): the program that shows in the process list. env VAR=x prog, flatpak run ... app."""
    a = list(argv)
    while a and (a[0] == "env" or re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", a[0])):
        a.pop(0)
    if not a:
        return "", ""
    if os.path.basename(a[0]) == "flatpak" and "run" in a:
        rest = [x for x in a[a.index("run") + 1:] if not x.startswith("-")]
        return "flatpak", (rest[0] if rest else "")
    return os.path.basename(a[0]), ""


def source_of(path, ent):
    """Where the app came from: pacman / aur / flatpak / local (a file in your home) / unknown, with the package or app id."""
    if "/flatpak/exports/" in path:
        app = os.path.basename(path)[:-8]
        return {"kind": "flatpak", "pkg": app, "scope": "user" if path.startswith(HOME) else "system"}
    if path.startswith(HOME):
        for d in data_dirs():                       # a copy of a system entry ("Edit launcher entry" makes one): the package is the system one's
            other = os.path.join(d, os.path.basename(path))
            if not other.startswith(HOME) and os.path.isfile(other):
                return source_of(other, ent)
        return {"kind": "local", "pkg": ""}
    pkg = out(["pacman", "-Qoq", path]).strip().splitlines()
    if pkg and valid(pkg[0]):
        foreign = pkg[0] in out(["pacman", "-Qmq"]).split()
        return {"kind": "aur" if foreign else "pacman", "pkg": pkg[0]}
    return {"kind": "unknown", "pkg": ""}


def appimage_of(argv):
    for a in argv:
        if a.lower().endswith(".appimage") and os.path.isfile(a) and a.startswith(HOME):
            return a
    return ""


def running_pids(argv, src):
    prog, fid = real_cmd(argv)
    if prog == "flatpak" and fid:
        return [1] if fid in out(["flatpak", "ps", "--columns=application"]) else []
    if not prog:
        return []
    r = out(["pgrep", "-x", prog[:15]]).split()
    return [int(x) for x in r if x.isdigit() and int(x) != os.getpid()]


def app_dirs(ent, did, argv):
    """Config / data / cache folders that exist and clearly belong to this app (exact names only, never a pattern)."""
    prog, fid = real_cmd(argv)
    names = []
    for n in (prog, fid, did, ent.get("Name", ""), ent.get("Name", "").lower(), ent.get("Name", "").replace(" ", "-").lower()):
        if n and n not in names and n not in ("flatpak", "env", "sh", "bash", "python", "python3", "java", "wine") and "/" not in n:
            names.append(n)
    res = {"config": [], "data": [], "cache": []}
    for kind, base in (("config", ".config"), ("data", ".local/share"), ("cache", ".cache")):
        for n in names:
            p = os.path.join(HOME, base, n)
            if os.path.isdir(p) and p not in res[kind]:
                res[kind].append(p)
    if fid:
        p = os.path.join(HOME, ".var/app", fid)
        if os.path.isdir(p):
            res["config"].append(p)
    return res


def hidden_ids():
    try:
        with open(HIDDEN, encoding="utf-8") as f:
            return {x.strip() for x in f if x.strip()}
    except OSError:
        return set()


def set_hidden(did, on):
    ids = hidden_ids()
    (ids.add if on else ids.discard)(did)
    os.makedirs(os.path.dirname(HIDDEN), exist_ok=True)
    with open(HIDDEN + ".tmp", "w", encoding="utf-8") as f:
        f.write("".join(i + "\n" for i in sorted(ids)))
    os.replace(HIDDEN + ".tmp", HIDDEN)


class Ctx:
    def __init__(self, did):
        self.id = did[:-8] if did.endswith(".desktop") else did
        self.path = find_desktop(self.id)
        self.ent = read_desktop(self.path) if self.path else {}
        self.argv = exec_argv(self.ent)
        self.src = source_of(self.path, self.ent) if self.path else {"kind": "unknown", "pkg": ""}
        self.name = self.ent.get("Name", self.id)
        self.appimage = appimage_of(self.argv)
        self.dirs = app_dirs(self.ent, self.id, self.argv) if self.ent else {"config": [], "data": [], "cache": []}


# ---------------------------------------------------------------- the menu

def build_actions(c):
    k, pkg = c.src["kind"], c.src["pkg"]
    pids = running_pids(c.argv, c.src) if c.argv else []
    hid = c.id in hidden_ids()
    a = []
    if not c.path:
        return {"ok": False, "id": c.id, "name": c.name, "source": "unknown", "pkg": "", "running": False, "hidden": hid, "actions": []}

    def add(i, label, desc="", danger=False, confirm=False):
        a.append({"id": i, "label": label, "desc": desc, "danger": danger, "confirm": confirm})

    # the order is the order of use: what it is doing now, then the ones you came for (uninstall, debug, logs), then the housekeeping
    if pids:
        add("restart", "Restart", "Close it and start it again")
        add("kill", "Force quit", "Kill it now (unsaved work is lost)", danger=True, confirm=True)
    if k in ("pacman", "aur", "flatpak") or (k == "local" and c.path):
        add("uninstall", "Uninstall", {"pacman": "pacman -Rns " + pkg, "aur": "pacman -Rns " + pkg,
                                       "flatpak": "flatpak uninstall " + pkg}.get(k, "Removes the launcher entry (and an AppImage, if you say so)"),
            danger=True)
    if c.argv:
        add("debug", "Run with debug output", "Start it in a terminal and keep what it prints")
        add("logs", "Show logs and crashes", "Its last debug run, the journal and any crash dump")
    if k in ("pacman", "aur", "flatpak"):
        add("details", "Details", "Version, size, what needs it")
        add("reinstall", "Reinstall", "Fetch and install the same package again")
    if k in ("pacman", "aur"):
        add("files", "Files it installed", "Every file the package put on the disk")
    if c.dirs["config"] or c.dirs["data"]:
        add("folder", "Open its settings folder", "")
    if c.dirs["cache"]:
        add("clear_cache", "Clear its cache", "Safe: it rebuilds the cache when it needs it")
    if c.dirs["config"]:
        add("reset", "Reset its settings", "Moves it aside (a backup is kept); the app starts fresh", danger=True)
    if c.path:
        add("edit_entry", "Edit launcher entry", "Name, icon, command (a copy in your home folder)")
    if c.argv:
        add("copy_cmd", "Copy launch command", "")
    add("unhide" if hid else "hide", "Show in launcher" if hid else "Hide from launcher",
        "It is still found after typing  ." if not hid else "")
    return {"ok": bool(c.path), "id": c.id, "name": c.name, "source": k, "pkg": pkg, "running": bool(pids),
            "hidden": hid, "actions": a}


# ---------------------------------------------------------------- actions that open a terminal

def in_terminal(action, did, extra=()):
    env = dict(os.environ)
    return detached(["bash", APPS_SH, "term-exec", sys.executable, SELF, "_term", action, did, *extra], env=env)


def pause():
    try:
        input("\n  Press Enter to close ")
    except (EOFError, KeyboardInterrupt):
        pass


def ask(q):
    try:
        return input("  " + q + " [y/N] ").strip().lower() in ("y", "yes")
    except (EOFError, KeyboardInterrupt):
        print()
        return False


def head(title, c=None):
    print("\n  \033[1m%s\033[0m" % title)
    if c is not None:
        print("  %s%s" % ({"pacman": "package ", "aur": "AUR package ", "flatpak": "flatpak ", "local": "a launcher entry in your home folder",
                            "unknown": "not from a package"}[c.src["kind"]], c.src["pkg"]))
    print()


def run(argv):
    print("  $ " + " ".join(shlex.quote(x) for x in argv) + "\n")
    try:
        return subprocess.call(argv)
    except OSError as e:
        print("  could not start %s: %s" % (argv[0], e))
        return 127


def fmt_size(p):
    t = out(["du", "-sh", p], timeout=30).split()
    return t[0] if t else "?"


def t_uninstall(c):
    head("Uninstall " + c.name, c)
    k, pkg = c.src["kind"], c.src["pkg"]
    rc = 1
    if k in ("pacman", "aur"):
        req = [l for l in out(["pacman", "-Qi", pkg]).splitlines() if l.startswith("Required By")]
        if req and "None" not in req[0]:
            print("  " + req[0].replace("  ", " ") + "\n  (pacman will refuse while something still needs it)\n")
        print("  -Rns also removes dependencies nothing else needs, and the package's system config files.\n  Your own settings in ~/.config stay (use \"Reset its settings\" for those).\n")
        rc = run(["sudo", "pacman", "-Rns", pkg])
    elif k == "flatpak":
        scope = "--user" if c.src.get("scope") == "user" else "--system"
        cmd = ["flatpak", "uninstall", scope]
        if ask("Also delete its data (~/.var/app/%s)?" % pkg):
            cmd.append("--delete-data")
        rc = run(cmd + [pkg])
    elif k == "local":
        rc = 0
        if ask("Remove the launcher entry %s ?" % c.path):
            os.remove(c.path)
            print("  removed.")
        else:
            rc = 1
        if rc == 0 and c.appimage and ask("Also delete the AppImage %s (%s)?" % (c.appimage, fmt_size(c.appimage))):
            os.remove(c.appimage)
            print("  removed.")
    else:
        print("  This app is not from a package or a flatpak, so there is nothing safe to remove from here.")
    if rc == 0:
        notify("Uninstalled", c.name)
    pause()


def t_reinstall(c):
    head("Reinstall " + c.name, c)
    k, pkg = c.src["kind"], c.src["pkg"]
    if k == "pacman":
        run(["sudo", "pacman", "-S", pkg])
    elif k == "aur":
        helper = which("paru") or which("yay")
        if helper:
            run([helper, "-S", pkg])
        else:
            print("  Needs an AUR helper (paru or yay).")
    elif k == "flatpak":
        run(["flatpak", "install", "--reinstall", "--" + c.src.get("scope", "user"), pkg])
    pause()


def t_debug(c):
    head("Debug run: " + c.name)
    if not c.argv:
        print("  Its launcher entry has no command.")
        return pause()
    os.makedirs(os.path.join(STATE, "app-debug"), exist_ok=True)
    log = os.path.join(STATE, "app-debug", c.id + ".log")
    env = dict(os.environ, RUST_BACKTRACE="1", G_MESSAGES_DEBUG="all", QT_FORCE_STDERR_LOGGING="1", ELECTRON_ENABLE_LOGGING="1")
    cwd = c.ent.get("Path") if os.path.isdir(c.ent.get("Path", "")) else None
    print("  $ " + " ".join(shlex.quote(x) for x in c.argv))
    print("  (RUST_BACKTRACE, G_MESSAGES_DEBUG and Qt / Electron logging are on; Ctrl+C stops it; the log is kept: %s)\n" % log)
    cap, written, code = 5 * 1048576, 0, None
    try:
        with open(log, "w", encoding="utf-8", errors="replace") as lf:
            lf.write("# %s  %s\n" % (time.strftime("%F %T"), " ".join(c.argv)))
            p = subprocess.Popen(c.argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, cwd=cwd,
                                 text=True, errors="replace", start_new_session=True)
            try:
                for line in p.stdout:
                    print(line, end="")
                    if written < cap:
                        lf.write(line)
                        written += len(line)
                code = p.wait()
            except KeyboardInterrupt:
                os.killpg(p.pid, signal.SIGTERM)
                code = p.wait()
                print("\n  stopped.")
            lf.write("\n# exit code %s\n" % code)
    except OSError as e:
        print("  could not start it: %s" % e)
        return pause()
    if code is not None and code < 0:
        try:
            print("\n  It was killed by %s." % signal.Signals(-code).name)
        except ValueError:
            print("\n  It was killed by signal %d." % -code)
    elif code:
        print("\n  It exited with code %d (not 0 means it stopped with an error: read the last lines above)." % code)
    else:
        print("\n  It exited cleanly.")
    pause()


def t_logs(c):
    prog, fid = real_cmd(c.argv)
    parts = []
    log = os.path.join(STATE, "app-debug", c.id + ".log")
    if os.path.isfile(log):
        with open(log, encoding="utf-8", errors="replace") as f:
            tail = f.read().splitlines()[-300:]
        parts.append("== last debug run (%s) ==\n" % time.strftime("%F %T", time.localtime(os.path.getmtime(log))) + "\n".join(tail))
    else:
        parts.append("== last debug run ==\nnone yet: use \"Run with debug output\" and the next run is kept here.")
    if prog and prog != "flatpak":
        j = out(["journalctl", "--user", "-b", "--no-pager", "-n", "400", "-t", prog], timeout=20) or \
            out(["journalctl", "-b", "--no-pager", "-n", "400", "_COMM=" + prog[:15]], timeout=20)
        parts.append("== journal (this boot) ==\n" + (j.strip() or "nothing logged under the name %s." % prog))
        cd = out(["coredumpctl", "list", "--no-pager", prog], timeout=20)
        parts.append("== crash dumps ==\n" + (cd.strip() or "none (or systemd-coredump is not on)."))
    text = "\n\n".join(parts) + "\n"
    os.makedirs(STATE, exist_ok=True)
    tmp = os.path.join(STATE, "app-log-%s.txt" % c.id)
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    if which("less"):
        subprocess.call(["less", "-R", "+G", tmp])
    else:
        print(text)
        pause()
    try:
        os.remove(tmp)
    except OSError:
        pass


def t_details(c):
    k, pkg = c.src["kind"], c.src["pkg"]
    cmd = {"pacman": ["pacman", "-Qi", pkg], "aur": ["pacman", "-Qi", pkg], "flatpak": ["flatpak", "info", pkg]}.get(k)
    text = out(cmd, 20) if cmd else ""
    if which("less") and text:
        tmp = os.path.join(STATE, "app-info-%s.txt" % c.id)
        os.makedirs(STATE, exist_ok=True)
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(text)
        subprocess.call(["less", "-R", tmp])
        os.remove(tmp)
    else:
        print(text or "  nothing to show.")
        pause()


def t_files(c):
    text = out(["pacman", "-Ql", c.src["pkg"]], 20)
    tmp = os.path.join(STATE, "app-files-%s.txt" % c.id)
    os.makedirs(STATE, exist_ok=True)
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text or "nothing listed.\n")
    subprocess.call(["less", "-R", tmp]) if which("less") else print(text)
    os.remove(tmp)


def t_clear_cache(c):
    head("Clear the cache of " + c.name)
    for p in c.dirs["cache"]:
        print("  %s   %s" % (fmt_size(p), p))
    if ask("\n  Delete these folders?"):
        for p in c.dirs["cache"]:
            if p.startswith(os.path.join(HOME, ".cache") + os.sep):
                shutil.rmtree(p, ignore_errors=True)
        print("  done.")
    pause()


def t_reset(c):
    head("Reset the settings of " + c.name)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    for p in c.dirs["config"]:
        print("  %s   %s\n     becomes %s.halcyon-bak-%s" % (fmt_size(p), p, p, stamp))
    print("\n  Close the app first. To go back, move the backup folder to its old name.")
    if ask("\n  Move these folders aside?"):
        for p in c.dirs["config"]:
            try:
                os.rename(p, "%s.halcyon-bak-%s" % (p, stamp))
            except OSError as e:
                print("  could not move %s: %s" % (p, e))
        print("  done: the app starts fresh next time.")
    pause()


TERM = {"uninstall": t_uninstall, "reinstall": t_reinstall, "debug": t_debug, "logs": t_logs, "details": t_details, "files": t_files,
        "clear_cache": t_clear_cache, "reset": t_reset}


# ---------------------------------------------------------------- actions that do not need one

def kill(c):
    prog, fid = real_cmd(c.argv)
    if prog == "flatpak" and fid:
        subprocess.call(["flatpak", "kill", fid])
    elif prog:
        subprocess.call(["pkill", "-x", prog[:15]])


def launch(c):
    if which("gtk-launch"):
        return detached(["gtk-launch", c.id])
    return bool(c.argv) and detached(c.argv, cwd=c.ent.get("Path") if os.path.isdir(c.ent.get("Path", "")) else None)


def do(action, did):
    c = Ctx(did)
    if not c.path:
        notify("App manager", "No launcher entry found for " + did)
        return 1
    if action in TERM:
        if action == "files" and c.src["kind"] not in ("pacman", "aur"):
            return 1
        return 0 if in_terminal(action, c.id) else 1
    if action == "kill":
        kill(c)
    elif action == "restart":
        kill(c)
        time.sleep(0.8)
        launch(c)
    elif action == "folder":
        d = (c.dirs["config"] + c.dirs["data"])[0]
        detached(["bash", APPS_SH, "run", "files", d])
    elif action == "edit_entry":
        dst = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share"), "applications", c.id + ".desktop")
        if not os.path.isfile(dst):
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copyfile(c.path, dst)
        detached(["bash", APPS_SH, "run", "editor", dst])
    elif action == "copy_cmd":
        if which("wl-copy"):
            p = subprocess.Popen(["wl-copy"], stdin=subprocess.PIPE)
            p.communicate(" ".join(shlex.quote(x) for x in c.argv).encode())
    elif action in ("hide", "unhide"):
        set_hidden(c.id, action == "hide")
    else:
        return 2
    return 0


# ---------------------------------------------------------------- install

def aur_helper():
    return which("paru") or which("yay")


def parse_pacman_ss(text):
    res, cur = [], None
    for line in text.splitlines():
        if line and not line[0].isspace():
            m = re.match(r"^(\S+?)/(\S+)\s+(\S+)(.*)$", line)
            if m:
                repo, name, ver, rest = m.groups()
                cur = {"source": "aur" if repo == "aur" else "repo", "id": name, "name": name, "version": ver, "desc": "",
                       "installed": "[installed" in rest or "(Installed" in rest}
                res.append(cur)
        elif cur is not None and not cur["desc"]:
            cur["desc"] = line.strip()
    return res


def search(q):
    q = " ".join(q.split())[:80]
    if len(q) < 2:
        return []
    res = []
    helper = aur_helper()
    if helper:
        res += parse_pacman_ss(out([helper, "-Ss", "--color", "never", "--", q], timeout=25))
    elif which("pacman"):
        res += parse_pacman_ss(out(["pacman", "-Ss", "--color", "never", "--", q]))
    if which("flatpak"):
        have = set(out(["flatpak", "list", "--app", "--columns=application"]).split())
        t = out(["flatpak", "search", "--columns=application,name,description,version", q], timeout=25)
        for line in t.splitlines():
            f = line.split("\t")
            if len(f) >= 2 and valid(f[0].strip()):
                res.append({"source": "flatpak", "id": f[0].strip(), "name": f[1].strip(), "desc": f[2].strip() if len(f) > 2 else "",
                            "version": f[3].strip() if len(f) > 3 else "", "installed": f[0].strip() in have})
    ql = q.lower()

    def rank(r):
        n = r["name"].lower()
        return (0 if n == ql else 1 if n.startswith(ql) else 2 if ql in n else 3, {"repo": 0, "flatpak": 1, "aur": 2}[r["source"]], len(n))
    res = [r for r in res if valid(r["id"])]
    res.sort(key=rank)
    per, final = {"repo": 0, "aur": 0, "flatpak": 0}, []
    for r in res:                                   # at most 6 of each source, so Flathub cannot push the repos out
        if per[r["source"]] < 6:
            per[r["source"]] += 1
            final.append(r)
    return final[:18]


def t_install(kind, name):
    print("\n  \033[1mInstall %s\033[0m  (%s)\n" % (name, kind))
    rc = 1
    if kind == "repo":
        rc = run(["sudo", "pacman", "-S", "--needed", name])
    elif kind == "aur":
        h = aur_helper()
        if h:
            print("  AUR packages are built from a recipe anyone can upload: read the PKGBUILD when the helper offers it.\n")
            rc = run([h, "-S", "--needed", name])
        else:
            print("  Needs an AUR helper (paru or yay).")
    elif kind == "flatpak":
        rc = run(["flatpak", "install", "flathub", name])
    if rc == 0:
        notify("Installed", name)
    pause()


def t_install_file(path):
    print("\n  \033[1mInstall %s\033[0m\n" % os.path.basename(path))
    low = path.lower()
    if re.search(r"\.pkg\.tar(\.\w+)?$", low):
        run(["sudo", "pacman", "-U", path])
    elif low.endswith(".appimage"):
        dest_dir = os.path.join(HOME, "Applications")
        os.makedirs(dest_dir, exist_ok=True)
        dest = os.path.join(dest_dir, os.path.basename(path))
        if os.path.abspath(path) != dest:
            shutil.copyfile(path, dest)
        os.chmod(dest, 0o755)
        stem = re.sub(r"\.appimage$", "", os.path.basename(path), flags=re.I)
        while re.search(r"[-_.](x86_64|x86-64|amd64|aarch64|x64|v?\d[\w.]*)$", stem, flags=re.I):      # Cool-App-2.0-x86_64 -> Cool-App
            stem = re.sub(r"[-_.](x86_64|x86-64|amd64|aarch64|x64|v?\d[\w.]*)$", "", stem, flags=re.I)
        stem = stem or "app"
        did = "appimage-" + re.sub(r"[^a-z0-9]+", "-", stem.lower()).strip("-")
        entry = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share"), "applications", did + ".desktop")
        os.makedirs(os.path.dirname(entry), exist_ok=True)
        with open(entry, "w", encoding="utf-8") as f:
            f.write("[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nTerminal=false\nCategories=Utility;\n"
                    % (stem.replace("-", " ").replace("_", " ").title(), shlex.quote(dest).replace("%", "%%")))
        print("  copied to %s\n  launcher entry: %s" % (dest, entry))
    elif low.endswith((".flatpakref", ".flatpak")):
        run(["flatpak", "install", path])
    else:
        print("  I can install .pkg.tar.zst, .AppImage, .flatpakref and .flatpak files.")
    pause()


# ---------------------------------------------------------------- main

def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    cmd = argv[1]
    if cmd == "actions" and len(argv) == 3 and valid(argv[2].removesuffix(".desktop")):
        print(json.dumps(build_actions(Ctx(argv[2]))))
        return 0
    if cmd == "do" and len(argv) == 4 and valid(argv[3].removesuffix(".desktop")):
        return do(argv[2], argv[3])
    if cmd == "_term" and len(argv) >= 4 and argv[2] in TERM and valid(argv[3]):
        c = Ctx(argv[3])
        if not c.path:
            print("  No launcher entry found for %s." % argv[3])
            return pause() or 1
        TERM[argv[2]](c)
        return 0
    if cmd == "search" and len(argv) >= 3:
        print(json.dumps(search(" ".join(argv[2:]))))
        return 0
    if cmd == "install" and len(argv) == 4 and argv[2] in ("repo", "aur", "flatpak") and valid(argv[3]):
        return 0 if detached(["bash", APPS_SH, "term-exec", sys.executable, SELF, "_install", argv[2], argv[3]]) else 1
    if cmd == "_install" and len(argv) == 4 and argv[2] in ("repo", "aur", "flatpak") and valid(argv[3]):
        t_install(argv[2], argv[3])
        return 0
    if cmd == "install-file" and len(argv) == 3 and os.path.isfile(argv[2]):
        return 0 if detached(["bash", APPS_SH, "term-exec", sys.executable, SELF, "_installfile", os.path.abspath(argv[2])]) else 1
    if cmd == "_installfile" and len(argv) == 3 and os.path.isfile(argv[2]):
        t_install_file(argv[2])
        return 0
    if cmd in ("hide", "unhide") and len(argv) == 3 and valid(argv[2].removesuffix(".desktop")):
        set_hidden(argv[2].removesuffix(".desktop"), cmd == "hide")
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
