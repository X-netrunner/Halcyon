"""scripts/app-manager.py: python3 tests/test_app_manager.py   (a temporary HOME and stub programs; nothing real is touched)"""
import importlib.util
import io
import json
import os
import stat
import sys
import tempfile
from contextlib import redirect_stdout

here = os.path.dirname(os.path.abspath(__file__))
root = tempfile.mkdtemp(prefix="halcyon-am-test-")
tmp = os.path.join(root, "home")                       # the home folder; the fake /usr is next to it, not inside it
os.makedirs(tmp)
bindir = os.path.join(root, "bin")
os.makedirs(bindir)
calls = os.path.join(tmp, "calls.log")
os.environ.update({"HOME": tmp, "HALCYON_STATE": os.path.join(tmp, "state"), "XDG_DATA_HOME": os.path.join(tmp, ".local/share"),
                   "XDG_DATA_DIRS": os.path.join(root, "usr/share"), "PATH": bindir + ":/usr/bin:/bin"})


def stub(name, body):
    p = os.path.join(bindir, name)
    with open(p, "w") as f:
        f.write("#!/bin/sh\n" + body + "\n")
    os.chmod(p, os.stat(p).st_mode | stat.S_IXUSR)


# pacman: firefox is a repo package (owns /usr/share/applications/firefox.desktop), discord-x an AUR one
stub("pacman", f'''echo "pacman $*" >> {calls}
case "$1" in
  -Qoq) case "$2" in *firefox.desktop) echo firefox;; *discordx.desktop) echo discord-x;; esac;;
  -Qmq) echo discord-x;;
  -Qi) printf 'Name : %s\\nRequired By : None\\n' "$2";;
  -Ss) printf 'extra/firefox 130.0-1 [installed]\\n    Fast browser\\nextra/firefox-i18n 130.0-1\\n    Languages\\naur/firefoxer 1.0-1\\n    Fox\\n';;
esac
exit 0''')
stub("sudo", f'echo "sudo $*" >> {calls}')
stub("pgrep", 'if [ "$2" = firefox ]; then echo 4242; fi')
stub("notify-send", "true")
stub("flatpak", f'''echo "flatpak $*" >> {calls}
case "$1" in search) printf 'org.mozilla.firefox\\tFirefox\\tBrowser\\t130\\n';; list) :;; esac
exit 0''')

apps = os.path.join(root, "usr/share/applications")
os.makedirs(apps)
os.makedirs(os.path.join(tmp, ".local/share/applications"))


def desktop(path, name, exec_, extra=""):
    with open(path, "w") as f:
        f.write(f"[Desktop Entry]\nType=Application\nName={name}\nName[de]=Feuerfuchs\nExec={exec_}\n{extra}")


desktop(os.path.join(apps, "firefox.desktop"), "Firefox", "firefox %u")
desktop(os.path.join(apps, "discordx.desktop"), "Discord X", "env FOO=1 discord-x --flag %U")
fpx = os.path.join(tmp, ".local/share/flatpak/exports/share/applications")
os.makedirs(fpx)
desktop(os.path.join(fpx, "org.gimp.GIMP.desktop"), "GIMP", "flatpak run --branch=stable --arch=x86_64 org.gimp.GIMP")
appimg = os.path.join(tmp, "Applications/Tool-1.2.AppImage")
os.makedirs(os.path.dirname(appimg))
open(appimg, "w").write("x")
desktop(os.path.join(tmp, ".local/share/applications/tool.desktop"), "Tool", appimg)
os.makedirs(os.path.join(tmp, ".config/firefox"))
os.makedirs(os.path.join(tmp, ".cache/firefox"))
open(os.path.join(tmp, ".config/firefox/prefs.js"), "w").write("x")
desktop(os.path.join(apps, "broken.desktop"), "Broken", "'unterminated")
desktop(os.path.join(apps, "crashy.desktop"), "Crashy", f"sh -c 'echo boom >&2; exit 3'")
desktop(os.path.join(apps, "pyapp.desktop"), "Pyapp", f"{sys.executable} -c \"print('hello from app')\"")

spec = importlib.util.spec_from_file_location("am", os.path.join(here, "..", "scripts", "app-manager.py"))
am = importlib.util.module_from_spec(spec)
spec.loader.exec_module(am)
bad = n = 0


def check(label, got, want):
    global bad, n
    n += 1
    if got != want:
        bad += 1
        print(f"FAIL {label}: {got!r} (want {want!r})")


def acts(did):
    return am.build_actions(am.Ctx(did))


def ids(did):
    return [a["id"] for a in acts(did)["actions"]]


def term(action, did, stdin="y\n"):
    sys.stdin = io.StringIO(stdin)
    buf = io.StringIO()
    with redirect_stdout(buf):
        am.TERM[action](am.Ctx(did))
    sys.stdin = sys.__stdin__
    return buf.getvalue()


def calllog():
    return open(calls).read() if os.path.exists(calls) else ""


# ---- what is it, where from
a = acts("firefox")
check("firefox source", (a["source"], a["pkg"], a["running"]), ("pacman", "firefox", True))
check("firefox menu: the asked-for rows come first", ids("firefox"), ["restart", "kill", "uninstall", "debug", "logs", "details", "reinstall", "files",
                                                                        "folder", "clear_cache", "reset", "edit_entry", "copy_cmd", "hide"])
check("kill asks twice", [x["confirm"] for x in a["actions"] if x["id"] == "kill"], [True])
check("aur", (acts("discordx")["source"], acts("discordx")["pkg"], acts("discordx")["running"]), ("aur", "discord-x", False))
g = acts("org.gimp.GIMP")
check("flatpak", (g["source"], g["pkg"]), ("flatpak", "org.gimp.GIMP"))
check("flatpak has no file list", "files" in ids("org.gimp.GIMP"), False)
t = acts("tool")
check("local", (t["source"], "uninstall" in ids("tool"), "details" in ids("tool")), ("local", True, False))
check("unknown app: nothing to offer", acts("nosuchapp")["actions"], [])
check("translated Name[de] is not the name", am.Ctx("firefox").name, "Firefox")
check("field codes are gone", am.Ctx("discordx").argv, ["env", "FOO=1", "discord-x", "--flag"])
check("unreadable Exec", am.Ctx("broken").argv, [])
check("no debug row without a command", "debug" in ids("broken"), False)
check("real_cmd skips env", am.real_cmd(am.Ctx("discordx").argv), ("discord-x", ""))
check("real_cmd flatpak", am.real_cmd(am.Ctx("org.gimp.GIMP").argv), ("flatpak", "org.gimp.GIMP"))

# an edited copy in the home folder is still the package's app
import shutil
shutil.copyfile(os.path.join(apps, "firefox.desktop"), os.path.join(tmp, ".local/share/applications/firefox.desktop"))
check("edited copy keeps the package", (acts("firefox")["source"], acts("firefox")["pkg"]), ("pacman", "firefox"))
os.remove(os.path.join(tmp, ".local/share/applications/firefox.desktop"))

# ---- names from the launcher are checked
for bad_id in ["a;b", "$(x)", "../x", "-rf", "a b", "", "a" * 300, "x/y"]:
    check("rejects " + repr(bad_id)[:20], am.valid(bad_id), False)
for ok_id in ["firefox", "org.gimp.GIMP", "steam_app_220", "discord-x", "libreoffice-writer", "app@2"]:
    check("accepts " + ok_id, am.valid(ok_id), True)
check("main refuses a bad id", am.main(["x", "actions", "a;b"]), 2)
check("main refuses a bad install name", am.main(["x", "install", "repo", "a;rm"]), 2)
check("main refuses a bad source", am.main(["x", "install", "evil", "vim"]), 2)

# ---- hide / unhide
am.set_hidden("firefox", True)
check("hidden", (acts("firefox")["hidden"], "unhide" in ids("firefox")), (True, True))
am.set_hidden("firefox", False)
check("unhidden", acts("firefox")["hidden"], False)
check("hidden file is clean", open(am.HIDDEN).read(), "")

# ---- terminal actions
open(calls, "w").close()
o = term("uninstall", "firefox")
check("pacman uninstall", "sudo pacman -Rns firefox" in calllog(), True)
open(calls, "w").close()
term("uninstall", "org.gimp.GIMP", "y\n")
check("flatpak uninstall asks about data", "flatpak uninstall --user --delete-data org.gimp.GIMP" in calllog(), True)
open(calls, "w").close()
term("uninstall", "org.gimp.GIMP", "n\n")
check("flatpak uninstall, keep data", "flatpak uninstall --user org.gimp.GIMP" in calllog(), True)
term("uninstall", "tool", "n\n")
check("local: n keeps everything", (os.path.exists(appimg), os.path.exists(os.path.join(tmp, ".local/share/applications/tool.desktop"))), (True, True))
term("uninstall", "tool", "y\nn\n")
check("local: y removes the entry only", (os.path.exists(appimg), os.path.exists(os.path.join(tmp, ".local/share/applications/tool.desktop"))), (True, False))
desktop(os.path.join(tmp, ".local/share/applications/tool.desktop"), "Tool", appimg)
term("uninstall", "tool", "y\ny\n")
check("local: y y removes the AppImage too", os.path.exists(appimg), False)
open(calls, "w").close()
term("reinstall", "firefox", "\n")
check("reinstall", "sudo pacman -S firefox" in calllog(), True)

o = term("clear_cache", "firefox", "n\n")
check("cache kept on n", os.path.isdir(os.path.join(tmp, ".cache/firefox")), True)
term("clear_cache", "firefox", "y\n")
check("cache gone on y", os.path.isdir(os.path.join(tmp, ".cache/firefox")), False)
term("reset", "firefox", "n\n")
check("settings kept on n", os.path.isfile(os.path.join(tmp, ".config/firefox/prefs.js")), True)
term("reset", "firefox", "y\n")
bak = [d for d in os.listdir(os.path.join(tmp, ".config")) if d.startswith("firefox.halcyon-bak-")]
check("settings moved aside, not deleted", (os.path.isdir(os.path.join(tmp, ".config/firefox")), len(bak)), (False, 1))
check("backup holds the file", os.path.isfile(os.path.join(tmp, ".config", bak[0], "prefs.js")), True)

o = term("debug", "pyapp", "\n")
check("debug shows output", "hello from app" in o and "exited cleanly" in o, True)
check("debug keeps the log", "hello from app" in open(os.path.join(tmp, "state/app-debug/pyapp.log")).read(), True)
o = term("debug", "crashy", "\n")
check("debug reports a failing exit", "boom" in o and "code 3" in o, True)

# ---- search
r = am.search("firefox")
check("search ranks the exact name first", r[0]["name"], "firefox")
check("search keeps sources apart", sorted({x["source"] for x in r}), ["aur", "flatpak", "repo"])
check("search sees what is installed", [x["installed"] for x in r if x["id"] == "firefox"], [True])
check("search short text", am.search("f"), [])

# ---- install file: AppImage gets a launcher entry
src = os.path.join(tmp, "Downloads/Cool-App-2.0-x86_64.AppImage")
os.makedirs(os.path.dirname(src))
open(src, "w").write("x")
term_out = io.StringIO()
sys.stdin = io.StringIO("\n")
with redirect_stdout(term_out):
    am.t_install_file(src)
sys.stdin = sys.__stdin__
ent = am.read_desktop(os.path.join(tmp, ".local/share/applications/appimage-cool-app.desktop"))
check("appimage entry", (ent.get("Name"), os.access(os.path.join(tmp, "Applications/Cool-App-2.0-x86_64.AppImage"), os.X_OK)), ("Cool App", True))

print(f"{n - bad}/{n} passed")
sys.exit(1 if bad else 0)
