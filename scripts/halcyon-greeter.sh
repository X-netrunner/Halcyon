#!/usr/bin/env bash
# halcyon-greeter.sh: Halcyon's own login screen (a greetd greeter, greeter/shell.qml), in the lock screen's look.
#
#   halcyon-greeter.sh install     set it up (asks for sudo once): greetd + cage, the greeter, /etc/greetd/config.toml, greetd enabled
#   halcyon-greeter.sh refresh     copy this Halcyon folder's login-screen files over the installed (root-owned) copy: run it after an update
#   halcyon-greeter.sh sync        copy your colours, wallpaper, picture and the user list for the greeter (no root; a user service does it for you)
#   halcyon-greeter.sh preview     open the login screen as a window in your running desktop, nothing is logged in (password: preview)
#                                  (try a layout: HALCYON_GREETER_LAYOUT=hearth|ledger|custom halcyon-greeter.sh preview; only the preview reads it)
#   halcyon-greeter.sh apply [greeter|lock]   what happens at boot: this login screen, or auto-login + the lock screen
#   halcyon-greeter.sh lockmode login|lock    what the lock screen is after sleep: login-screen look (no widgets) or the lock screen with widgets
#   halcyon-greeter.sh fingerprint on|off|status   let the login screen use the fingerprint reader (fprintd; asks for sudo)
#   halcyon-greeter.sh keyboard [LAYOUT [VARIANT [OPTIONS]]]   the keyboard the login screen types with (no argument: follow the system's)
#   halcyon-greeter.sh doctor     fix "[libseat] could not connect to socket /run/seatd.sock" at login (seatd + pam_systemd)
#   halcyon-greeter.sh status      what is set up
#   halcyon-greeter.sh remove      put your old login manager / tty1 setup back and delete the greeter
#
# What it changes: it enables greetd (the old display manager is only switched off, its name is saved), backs up
# /etc/greetd/config.toml, and removes the tty1 auto-login of the lock-screen login (greetd is the login now).
# Nothing takes effect until the next boot; Ctrl+Alt+F2 stays a normal text login the whole time.
set -u
here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
RICE="${HALCYON_DIR:-$(dirname "$here")}"
[ -f "$RICE/greeter/shell.qml" ] || RICE="$HOME/.config/Halcyon"
SRC="$RICE/greeter"
SHARE=/usr/local/share/halcyon-greeter
VAR=${HALCYON_GREETER_VAR:-/var/lib/halcyon-greeter}
CONF=/etc/greetd/config.toml
MARK="# halcyon-greeter"
GETTY=/etc/systemd/system/getty@tty1.service.d/halcyon-autologin.conf

say()  { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }
die() { say "halcyon-greeter: $*" >&2; exit 1; }

OWN="shell.qml users.sh sessions.sh features.sh halcyon-session greeter-compositor greeter-hypr.lua"   # the greeter's own files (halcyon-session is the executable wrapper greetd runs)
ART="Backdrop.qml ModeArt.qml BarStars.qml StarData.js LiveSky.qml"       # the lock screen's own art (constellation, sky): one source of truth, copied from the island
LAYOUTS="LoginState.qml LoginLayer.qml AccentWash.qml LoginField.qml LoginAvatar.qml LoginMenu.qml LoginWords.qml LoginInfo.qml TypePulse.qml GlyphFade.qml DragLift.qml PressShrink.qml LoginHearth.qml LoginLedger.qml LoginGlance.qml LoginChip.qml LoginCustom.qml LoginLayouts.js Greys.js HoldArea.qml GrowFrom.qml RubberBand.qml RoundBtn.qml Magnet.qml"   # the login layouts: ONE copy of each, in the island, used by the lock screen and (copied here) by the login screen
ART="$ART $LAYOUTS"
stage() {           # stage DIR: the greeter's files plus the shared art, as plain copies
  local d="$1" f
  for f in $OWN; do cp -f "$SRC/$f" "$d/$f" || return 1; done
  for f in $ART; do cp -f "$RICE/quickshell/island/$f" "$d/$f" || { say "missing $RICE/quickshell/island/$f"; return 1; }; done
}

mode_of() { case "$1" in halcyon-session|greeter-compositor) echo 755 ;; *) echo 644 ;; esac; }
share_stale() {     # 0 = the installed copy differs from this folder's files (or has a leftover); 1 = current, or not installed
  local d f stale=1
  [ -f "$SHARE/shell.qml" ] || return 1
  d="$(mktemp -d)" && stage "$d" >/dev/null 2>&1 || { rm -rf "$d"; return 1; }
  for f in $OWN $ART; do cmp -s "$d/$f" "$SHARE/$f" || stale=0; done
  [ -e "$SHARE/Geometry.qml" ] && stale=0
  rm -rf "$d"; return $stale
}
share_refresh() {   # copy the files over the root-owned copy (the boot login screen runs THAT copy, not this folder)
  local tmp f
  tmp="$(mktemp -d)" && stage "$tmp" || { say "could not stage the greeter files"; return 1; }
  for f in $OWN $ART; do as_root install -m "$(mode_of "$f")" -o root -g root "$tmp/$f" "$SHARE/$f" || { say "could not copy $f"; rm -rf "$tmp"; return 1; }; done
  as_root rm -f "$SHARE/Geometry.qml"
  rm -rf "$tmp"
}

sync_theme() {      # runs as the user; writes $VAR/theme.json, wallpaper, avatars
  [ -d "$VAR" ] && [ -w "$VAR" ] || { [ "${1:-}" = --quiet ] || say "Nothing to sync: $VAR is missing or not yours (run: halcyon-greeter.sh install)."; return 0; }
  python3 - "$VAR" "$HOME" "$RICE" <<'PY'
import json, os, pwd, re, shutil, glob, subprocess, sys
var, home, rice = sys.argv[1:4]
def rd(p, d=None):
    try:
        with open(p) as f: return f.read()
    except Exception: return d
def reencode(src, dst, size):
    # a picture is decoded by the greeter: when ImageMagick is there, hand it a clean, resized copy instead of the original file
    for tool in ("magick", "convert"):
        if shutil.which(tool):
            try:
                r = subprocess.run([tool, src + "[0]", "-auto-orient", "-resize", "%dx%d>" % (size, size), "-strip", dst], capture_output=True, timeout=60)
                if r.returncode == 0 and os.path.getsize(dst) > 0: return True
            except Exception: pass
    return False
look = {}
try:
    look = json.loads(rd(os.path.join(home, ".cache/island/greeter-look.json"), "{}"))
    if not isinstance(look, dict) or look.get("v") != 1: look = {}
except Exception: look = {}
pal = {}
try: pal = json.loads(rd(os.path.join(home, ".cache/island/palette.json"), "{}"))
except Exception: pass
opt = {}
try: opt = (json.loads(rd(os.path.join(home, ".local/state/island/settings.json"), "{}")) or {}).get("opt", {}) or {}
except Exception: pass
out = {k: pal[k] for k in ("bg", "surface", "accent", "accent2", "text", "muted") if k in pal}
out["look"] = look            # the lock screen's own look (palette, sizes, fonts, constellation); the greeter uses it when it is there
# background: the lock screen's own choice (wallpaper / solid / sky), or forced from Settings
gb = opt.get("greeterBg", "lock")
bgmode = look.get("bgMode", opt.get("lockBg", "solid")) if gb == "lock" else gb
want_wall = bgmode == "wallpaper"
out["bgMode"] = bgmode if bgmode in ("wallpaper", "solid", "sky") else "solid"
# wallpaper: the one on screen (line 2 of ~/.local/state/island/wallpaper); copied so the greeter user can read it
wp = (rd(os.path.join(home, ".local/state/island/wallpaper"), "") or "").split("\n")
wp = wp[1].strip() if len(wp) > 1 else ""
if want_wall and wp and os.path.isfile(wp) and not wp.lower().endswith((".mp4", ".webm", ".mkv", ".gif")):
    ext = os.path.splitext(wp)[1].lower() or ".jpg"
    dst = os.path.join(var, "wallpaper" + ext)
    try:
        for old in glob.glob(os.path.join(var, "wallpaper.*")):
            if old != dst: os.remove(old)
        if not os.path.exists(dst) or os.path.getmtime(dst) < os.path.getmtime(wp) or os.path.getsize(dst) != os.path.getsize(wp):
            if not reencode(wp, dst, 3840): shutil.copyfile(wp, dst)
            os.chmod(dst, 0o644)
        out["wallpaper"] = dst
    except Exception: pass
elif not want_wall:
    for old in glob.glob(os.path.join(var, "wallpaper.*")):
        try: os.remove(old)
        except Exception: pass
# font: the lock screen's font when it is installed for everyone (the greeter cannot see ~/.local/share/fonts), else the system sans
def system_font(name):
    try:
        r = subprocess.run(["fc-match", "-f", "%{family}|%{file}", name], capture_output=True, text=True, timeout=3).stdout
        fam, _, path = r.partition("|")
        if fam and not path.startswith(home): return fam.split(",")[0]
    except Exception: pass
    return ""
f = system_font(look.get("uiFont", "")) or system_font("sans")
if f: out["font"] = f
# the new login layouts' two other fonts: the lock screen's serif (the clock) and mono (the small captions), the same way (system-wide only)
fs = system_font(look.get("serifFont", "")) or system_font("serif")
if fs: out["serifFont"] = fs
fm = system_font(look.get("monoFont", "")) or system_font("monospace")
if fm: out["monoFont"] = fm
# avatars: only yours is copied (the greeter cannot read your home); other people's come from AccountsService when they have one.
# Users and sessions are NOT written here: the greeter reads them from the system itself (a file you can write must not decide who logs in or what runs).
avatars = {}
me = pwd.getpwuid(os.getuid()).pw_name
# the picture set in Halcyon comes first: the one the island shows (greeter-look.json "avatar"), then the one chosen in the
# profile (settings.json "profileAvatar"), then the usual places (same order as scripts/avatar.sh / `hal avatar`)
settings = {}
try: settings = json.loads(rd(os.path.join(home, ".local/state/island/settings.json"), "{}")) or {}
except Exception: settings = {}
def expand(p):
    p = (p or "").strip() if isinstance(p, str) else ""
    return os.path.join(home, p[1:].lstrip("/")) if p.startswith("~") else p
cands = [expand(look.get("avatar")), expand(settings.get("profileAvatar")),
         os.path.join(home, ".face"), os.path.join(home, ".face.icon"), "/var/lib/AccountsService/icons/" + me]
cands += [os.path.join(home, ".config/Halcyon/avatar." + e) for e in ("png", "jpg", "jpeg", "webp")]
cands += [os.path.join(home, "Pictures/avatar." + e) for e in ("png", "jpg", "jpeg", "webp")]
cands += glob.glob(os.path.join(home, ".local/state/island/avatar*")) + glob.glob(os.path.join(home, ".cache/island/avatar*"))
src = ""
for c in cands:
    if c and os.path.isfile(c) and os.path.getsize(c) > 0: src = c; break
if src:
    dst = os.path.join(var, "avatar-" + me + ".img")
    try:
        if not reencode(src, dst, 256): shutil.copyfile(src, dst)
        os.chmod(dst, 0o644); avatars[me] = dst
    except Exception: pass
else:
    try: os.remove(os.path.join(var, "avatar-" + me + ".img"))
    except Exception: pass
for p in pwd.getpwall():
    if p.pw_uid >= 1000 and p.pw_name != me and os.path.isfile("/var/lib/AccountsService/icons/" + p.pw_name):
        avatars[p.pw_name] = "/var/lib/AccountsService/icons/" + p.pw_name
out["avatars"] = avatars
out["blur"] = look.get("blur", opt.get("lockBlur", 40)) if gb == "lock" else opt.get("greeterBlur", opt.get("lockBlur", 40))
out["tint"] = look.get("tint", opt.get("lockTint", 0.55)) if gb == "lock" else opt.get("lockTint", 0.55)
# the options (Settings > Login screen)
# the constellation is ONE switch for the lock screen and the login screen (Settings > Lock screen)
out["stars"] = opt.get("starsLock", True) is not False
out["clock"] = opt.get("greeterClock", True) is not False
out["avatar"] = opt.get("greeterAvatar", True) is not False
out["seconds"] = opt.get("greeterSeconds", False) is True
out["power"] = opt.get("greeterPower", True) is not False
out["session"] = opt.get("greeterSession", True) is not False
out["battery"] = opt.get("greeterBattery", False) is True
out["wifi"] = opt.get("greeterWifi", False) is True
# the login layout (Settings > Login screen / the Login builder). Only DECORATION is written: a layout name from a fixed list, nine on / off
# switches and two clamped numbers. Never a user, a session, a command or a path; the greeter checks all of it again before it uses it.
LAYOUTS = ("classic", "hearth", "ledger", "glance", "custom")
PARTS = ("clock", "date", "avatar", "session", "power", "wifi", "battery", "keyboard", "fingerprint")
LEGACY = {"clock": "greeterClock", "avatar": "greeterAvatar", "session": "greeterSession", "power": "greeterPower", "wifi": "greeterWifi", "battery": "greeterBattery"}
PDEF = {"clock": True, "date": True, "avatar": True, "session": True, "power": True, "wifi": False, "battery": False, "keyboard": True, "fingerprint": True}
def num(v, lo, hi, d):
    try:
        v = float(v)
        if v != v or v in (float("inf"), float("-inf")): return d
        return max(lo, min(hi, v))
    except Exception: return d
lay = opt.get("loginLayout", "classic")
out["loginLayout"] = lay if isinstance(lay, str) and lay in LAYOUTS else "classic"
lp = opt.get("loginParts") if isinstance(opt.get("loginParts"), dict) else {}
parts = {}
for k in PARTS:
    if isinstance(lp.get(k), bool): parts[k] = lp[k]
    elif k in LEGACY and isinstance(opt.get(LEGACY[k]), bool): parts[k] = opt[LEGACY[k]]
    else: parts[k] = PDEF[k]
out["loginParts"] = parts
ll = opt.get("loginLook") if isinstance(opt.get("loginLook"), dict) else {}
dim = ll.get("dim", -1)
SYSPOS = ["auto", "bottom", "top", "top-left", "top-right", "bottom-left", "bottom-right", "off"]
out["loginLook"] = {"sysPos": ll.get("sysPos") if ll.get("sysPos") in SYSPOS else "auto",
                    "clockScale": num(ll.get("clockScale", 1), 0.6, 1.5, 1.0),
                    "dim": -1 if (not isinstance(dim, (int, float)) or isinstance(dim, bool) or dim < 0) else num(dim, 0, 0.9, -1),
                    "clock24": look.get("clock24") is True}
# the Glance layout's options: names from fixed lists, two switches, one clamped number and one short plain text. Nothing else.
gl = opt.get("loginGlance") if isinstance(opt.get("loginGlance"), dict) else {}
def pick(v, allowed, d): return v if isinstance(v, str) and v in allowed else d
import re as _re
msg = gl.get("message") if isinstance(gl.get("message"), str) else ""
out["loginGlance"] = {"style": pick(gl.get("style"), ("centre", "split", "minimal"), "centre"),
                      "chips": pick(gl.get("chips"), ("chips", "icons"), "chips"),
                      "power": pick(gl.get("power"), ("bar", "round", "off"), "bar"),
                      "clock": pick(gl.get("clock"), ("stacked", "inline"), "stacked"),
                      "media": gl.get("media") is not False, "notes": gl.get("notes") is not False,
                      "rest": int(round(num(gl.get("rest", 25), 5, 120, 25))),
                      "message": _re.sub(r"[\x00-\x1f\x7f<>\\]", "", msg)[:60]}
# "Your own" (the free layout): the list of pieces. Each piece is a kind from the fixed list at a place with a look; only those keys, only those
# values, never a user, a session, a command or a path. One of each kind (except text and line), at most 24, and ALWAYS one password box.
# (the island and the greeter clean the same list again with LoginLayouts.js: three checks, none trusts the one before)
KINDS = ("clock", "date", "greeting", "name", "avatar", "password", "status", "session", "keyboard", "wifi", "battery", "power", "label", "line")
MULTI = ("label", "line")
FONTS = ("sans", "serif", "mono")
COLORS = ("text", "accent", "accent2", "muted")
KDEF = {"clock": (0.5, 0.30, "sans", "text"), "date": (0.5, 0.40, "mono", "muted"), "greeting": (0.5, 0.20, "serif", "text"),
        "name": (0.5, 0.56, "sans", "accent"), "avatar": (0.5, 0.46, "sans", "accent"), "password": (0.5, 0.64, "mono", "text"),
        "status": (0.5, 0.70, "sans", "muted"), "session": (0.92, 0.06, "mono", "accent"), "keyboard": (0.80, 0.06, "mono", "muted"),
        "wifi": (0.70, 0.06, "mono", "muted"), "battery": (0.60, 0.06, "mono", "muted"), "power": (0.5, 0.93, "sans", "muted"),
        "label": (0.5, 0.12, "serif", "text"), "line": (0.5, 0.75, "sans", "muted")}
def isnum(v): return isinstance(v, (int, float)) and not isinstance(v, bool)
def fnum(v, lo, hi, d): return num(v, lo, hi, d) if isnum(v) else d
def clean_text(t):
    if not isinstance(t, str): return ""
    return re.sub(r"[\x00-\x1f\x7f<>\\]", "", t)[:60]
def clean_item(r):
    if not isinstance(r, dict) or r.get("kind") not in KINDS: return None
    k = r["kind"]; dx, dy, df, dc = KDEF[k]
    o = {"id": r["id"] if isinstance(r.get("id"), str) and re.fullmatch(r"[a-z0-9]{1,12}", r["id"]) else "", "kind": k,
         "x": fnum(r.get("x"), 0.02, 0.98, dx), "y": fnum(r.get("y"), 0.02, 0.98, dy), "scale": fnum(r.get("scale"), 0.4, 3, 1.0),
         "color": r["color"] if r.get("color") in COLORS else dc, "font": r["font"] if r.get("font") in FONTS else df,
         "italic": r["italic"] if isinstance(r.get("italic"), bool) else (k == "greeting"),
         "caps": r["caps"] if isinstance(r.get("caps"), bool) else (k in ("date", "session")),
         "bold": r["bold"] if isinstance(r.get("bold"), bool) else False, "opacity": fnum(r.get("opacity"), 0.2, 1, 1.0)}
    if k == "password":
        o["variant"] = r["variant"] if r.get("variant") in ("pill", "line") else "pill"; o["w"] = fnum(r.get("w"), 0.1, 0.7, 0.26)
    if k == "line": o["w"] = fnum(r.get("w"), 0.02, 0.7, 0.2)
    if k == "label": o["text"] = clean_text(r["text"]) if isinstance(r.get("text"), str) else "Welcome back"
    if k == "power": o["dir"] = r["dir"] if r.get("dir") in ("row", "column") else "row"
    return o
STARTER = [{"kind": "clock", "x": 0.5, "y": 0.24}, {"kind": "date", "x": 0.5, "y": 0.34}, {"kind": "avatar", "x": 0.5, "y": 0.48},
           {"kind": "name", "x": 0.5, "y": 0.58}, {"kind": "password", "x": 0.5, "y": 0.66, "w": 0.24}, {"kind": "status", "x": 0.5, "y": 0.72},
           {"kind": "power", "x": 0.5, "y": 0.93}, {"kind": "session", "x": 0.92, "y": 0.06}]     # what the island shows before anything was placed
def clean_items(raw):
    out, seen, used = [], set(), set()
    if not isinstance(raw, list): raw = STARTER
    if isinstance(raw, list):
        for r in raw:
            if len(out) >= 24: break
            o = clean_item(r)
            if o is None or (o["kind"] not in MULTI and o["kind"] in seen): continue
            seen.add(o["kind"])
            if o["id"] == "" or o["id"] in used:
                n = 1
                while "i%d" % n in used: n += 1
                o["id"] = "i%d" % n
            used.add(o["id"]); out.append(o)
    if "password" not in seen:
        n = 1
        while "i%d" % n in used: n += 1
        o = clean_item({"kind": "password", "id": "i%d" % n}); out.append(o)
    return out
if out["loginLayout"] == "custom":
    out["loginItems"] = clean_items(opt.get("loginItems"))
tmp = os.path.join(var, "theme.json.tmp")
with open(tmp, "w") as f: json.dump(out, f)
os.chmod(tmp, 0o644); os.replace(tmp, os.path.join(var, "theme.json"))
PY
  [ "${1:-}" = --quiet ] || say "Greeter theme synced."
}

# --- the session needs a seat: libseat asks seatd, then logind. "[libseat] could not connect to socket /run/seatd.sock" at login means
# neither answered: the PAM stack greetd uses has no pam_systemd (no logind session), and seatd was not running. Fix both.
pam_has_systemd() {   # does /etc/pam.d/$1 (or anything it includes) load pam_systemd?
  local f="/etc/pam.d/$1" line inc
  [ -r "$f" ] || return 1
  case " ${2:-} " in *" $1 "*) return 1 ;; esac
  grep -Eq '^[^#]*pam_systemd\.so' "$f" && return 0
  while read -r line; do
    inc="$(printf '%s\n' "$line" | awk '$1 !~ /^#/ && ($2 == "include" || $2 == "substack") { print $3 }')"
    [ -n "$inc" ] && pam_has_systemd "$inc" "${2:-} $1" && return 0
  done < "$f"
  return 1
}
seat_fix() {
  local me; me="${OWNER:-$(id -un)}"
  say "Checking the seat (logind / seatd) for the session..."
  if ! pam_has_systemd greetd; then
    say "  greetd's PAM stack has no pam_systemd: adding it (a backup is /etc/pam.d/greetd.halcyon-bak)"
    [ -e /etc/pam.d/greetd.halcyon-bak ] || { [ -f /etc/pam.d/greetd ] && as_root cp -a /etc/pam.d/greetd /etc/pam.d/greetd.halcyon-bak; }
    if [ -f /etc/pam.d/greetd ]; then printf '%s\n' "-session   optional   pam_systemd.so" | as_root tee -a /etc/pam.d/greetd >/dev/null
    else say "  /etc/pam.d/greetd does not exist: greetd cannot log anyone in without it"; fi
  else say "  PAM: pam_systemd is loaded for greetd sessions."; fi
  if ! have seatd; then
    if have pacman; then as_root pacman -S --needed --noconfirm seatd >/dev/null 2>&1 || say "  could not install seatd"
    elif have dnf; then as_root dnf install -y seatd >/dev/null 2>&1 || say "  could not install seatd"
    else say "  install the seatd package yourself (a fallback seat service)"; fi
  fi
  if have seatd; then
    as_root systemctl enable --now seatd.service >/dev/null 2>&1 || say "  could not start seatd.service"
    if getent group seat >/dev/null; then
      as_root usermod -aG seat "$me" 2>/dev/null && say "  you ($me) are in the 'seat' group (takes effect at your next login)"
      getent passwd greeter >/dev/null && as_root usermod -aG seat greeter 2>/dev/null
    else say "  no 'seat' group: libseat uses seatd only if your user may open /run/seatd.sock"; fi
    [ -S /run/seatd.sock ] && say "  seatd is running (/run/seatd.sock)." || say "  seatd is not running yet."
  fi
}

# --- the keyboard of the login screen. cage does NOT read the system keyboard setting: without XKB_DEFAULT_* it types a US layout, so a
# password with a "z" or a "-" typed on a German or French keyboard would be wrong at the login screen only. Taken from localectl
# (the X11 keyboard of the machine), or from /etc/greetd/halcyon-keyboard (layout|variant|options, written by `keyboard LAYOUT ...`).
KBFILE=/etc/greetd/halcyon-keyboard
kb_env() {          # prints " XKB_DEFAULT_LAYOUT=us,de XKB_DEFAULT_OPTIONS=..." (with a leading space) or nothing
  local l="" v="" o="" raw
  if [ -r "$KBFILE" ]; then
    IFS='|' read -r l v o < "$KBFILE" || true
  elif have localectl; then
    raw="$(localectl status 2>/dev/null)"
    l="$(printf '%s\n' "$raw" | sed -n 's/^ *X11 Layout: *//p' | head -n 1)"
    v="$(printf '%s\n' "$raw" | sed -n 's/^ *X11 Variant: *//p' | head -n 1)"
    o="$(printf '%s\n' "$raw" | sed -n 's/^ *X11 Options: *//p' | head -n 1)"
  fi
  case "$l" in ""|n/a) return 0 ;; esac
  case "$v" in n/a) v="" ;; esac
  case "$o" in n/a) o="" ;; esac
  l="$(printf '%s' "$l" | tr -cd 'A-Za-z0-9_,-')"; v="$(printf '%s' "$v" | tr -cd 'A-Za-z0-9_,-')"; o="$(printf '%s' "$o" | tr -cd 'A-Za-z0-9_:,-')"
  [ -n "$l" ] || return 0
  # several layouts and no key to switch between them: Alt+Shift (the login screen shows which key it is)
  case "$l" in *,*) case "$o" in *grp:*) ;; *) o="${o:+$o,}grp:alt_shift_toggle" ;; esac ;; esac
  printf ' XKB_DEFAULT_LAYOUT=%s' "$l"
  [ -n "$v" ] && printf ' XKB_DEFAULT_VARIANT=%s' "$v"
  [ -n "$o" ] && printf ' XKB_DEFAULT_OPTIONS=%s' "$o"
  return 0
}
write_conf() {      # /etc/greetd/config.toml: cage + the greeter, with the keyboard
  local kb; kb="$(kb_env)"
  as_root tee "$CONF" >/dev/null <<CFG
$MARK (written by Halcyon's scripts/halcyon-greeter.sh; halcyon-greeter.sh remove puts the old file back)
[terminal]
vt = 1

[default_session]
# greeter-compositor runs the greeter in a tiny Hyprland (tap-to-click), or in cage if that fails. Ctrl+Alt+F2 stays a text login.
# the greeter user often has no home folder: Quickshell's cache / state go to the greeter's own folder instead
# XKB_DEFAULT_*: the keyboard the password is typed on (halcyon-greeter.sh keyboard changes it)
command = "env XDG_CACHE_HOME=$VAR/state/cache XDG_STATE_HOME=$VAR/state/qs XDG_DATA_HOME=$VAR/state/data$kb $SHARE/greeter-compositor"
user = "greeter"
CFG
}

user_units() {      # a user service that re-syncs whenever the wallpaper palette changes
  local d="$HOME/.config/systemd/user"; mkdir -p "$d"
  cat > "$d/halcyon-greeter-sync.service" <<UNIT
[Unit]
Description=Copy Halcyon's colours and wallpaper to the login screen
[Service]
Type=oneshot
ExecStart=$RICE/scripts/halcyon-greeter.sh sync --quiet
UNIT
  cat > "$d/halcyon-greeter-sync.path" <<UNIT
[Unit]
Description=Watch Halcyon's palette for the login screen
[Path]
PathChanged=%h/.cache/island/palette.json
PathChanged=%h/.local/state/island/settings.json
PathChanged=%h/.cache/island/greeter-look.json
Unit=halcyon-greeter-sync.service
[Install]
WantedBy=default.target
UNIT
  if have systemctl && systemctl --user show-environment >/dev/null 2>&1; then
    systemctl --user daemon-reload; systemctl --user enable --now halcyon-greeter-sync.path >/dev/null 2>&1 || true
  fi
}

case "${1:-}" in
  install)
    # normally run as your own user (it asks for sudo). install.sh started with sudo / as root passes the owner instead:
    #   HALCYON_GREETER_OWNER=<you> halcyon-greeter.sh install
    if [ "$(id -u)" -eq 0 ]; then
      OWNER="${HALCYON_GREETER_OWNER:-${SUDO_USER:-}}"
      { [ -n "$OWNER" ] && [ "$OWNER" != root ] && getent passwd "$OWNER" >/dev/null; } \
        || die "run this as your own user (it asks for sudo), or as root with HALCYON_GREETER_OWNER=<your user>."
    else OWNER="$(id -un)"; fi
    have systemctl || die "this needs systemd."
    [ -f "$SRC/shell.qml" ] || die "greeter/shell.qml not found in $RICE."
    have quickshell || die "quickshell is not installed."
    miss=""; have greetd || miss="$miss greetd"; have cage || miss="$miss cage"; have seatd || miss="$miss seatd"
    if [ -n "$miss" ]; then
      if have pacman; then say "Installing:$miss"; as_root pacman -S --needed --noconfirm $miss || die "pacman could not install:$miss"
      elif have dnf; then say "Installing:$miss"; as_root dnf install -y $miss || die "dnf could not install:$miss (greetd needs Fedora 40+ / a copr)"
      else die "install these first:$miss (greetd and cage)"; fi
    fi
    [ -f /etc/pam.d/greetd ] || say "Warning: /etc/pam.d/greetd is missing; greetd may refuse logins until it exists."
    if ! getent passwd greeter >/dev/null; then
      as_root useradd -M -r -s /usr/bin/nologin -G video greeter 2>/dev/null || say "Warning: could not create the 'greeter' user (greetd's package normally makes it)."
    fi
    # the greeter, the data folder (yours: sync needs no root) and the greeter's own state folder
    as_root install -d -m 755 "$SHARE"
    tmp="$(mktemp -d)" && stage "$tmp" || die "could not stage the greeter files"
    for f in $OWN $ART; do as_root install -m "$(mode_of "$f")" -o root -g root "$tmp/$f" "$SHARE/$f" || die "could not copy $f"; done
    rm -rf "$tmp"
    as_root install -d -m 755 -o "$OWNER" "$VAR"
    as_root install -d -m 755 -o greeter "$VAR/state"
    as_root install -d -m 700 -o greeter "$VAR/state/cache" "$VAR/state/qs" "$VAR/state/data"
    # the old display manager: remembered, then replaced
    prev="$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service 2>/dev/null)"
    case "$prev" in greetd|display-manager|"") ;; *) [ -s "$VAR/previous-dm" ] || printf '%s\n' "$prev" | as_root tee "$VAR/previous-dm" >/dev/null ;; esac
    # greetd's config
    as_root install -d -m 755 /etc/greetd
    if [ -f "$CONF" ] && ! grep -q "$MARK" "$CONF" && [ ! -e "$CONF.halcyon-bak" ]; then as_root cp -a "$CONF" "$CONF.halcyon-bak"; fi
    write_conf || die "could not write $CONF"
    # greetd replaces the old display manager; the tty1 auto-login of the lock-screen login is not needed any more
    as_root systemctl enable --force greetd.service >/dev/null 2>&1 || die "could not enable greetd.service"
    if [ -f "$GETTY" ]; then as_root rm -f "$GETTY"; as_root rmdir "$(dirname "$GETTY")" 2>/dev/null; as_root systemctl daemon-reload; say "Removed the tty1 auto-login (greetd logs you in now)."; fi
    seat_fix
    if [ "$(id -u)" -eq 0 ]; then
      # the rest belongs to the owner: their tty1 auto-login line, the sync service and the first copy of their look
      ouid="$(id -u "$OWNER")"; ohome="$(getent passwd "$OWNER" | cut -d: -f6)"
      runuser -u "$OWNER" -- env HOME="$ohome" USER="$OWNER" XDG_RUNTIME_DIR="/run/user/$ouid" HALCYON_DIR="$RICE" bash "$0" user-finish \
        || say "Could not finish as $OWNER: run  $0 sync  as $OWNER once."
    else
      bash "$0" user-finish
    fi
    say ""
    say "Done. greetd and the Halcyon login screen start at the next boot."
    say "  try it now, safely:   $0 preview        (password: preview)"
    say "  if something breaks:  Ctrl+Alt+F2 -> log in -> $0 remove"
    ;;
  refresh)       # after an update: the boot login screen runs the root-owned copy in $SHARE, so it keeps the old files until this runs
    [ -f "$SHARE/shell.qml" ] || { say "The Halcyon login screen is not installed here: nothing to refresh."; exit 0; }
    if share_stale; then
      share_refresh || die "the login screen files were not updated."
      say "Login screen files updated in $SHARE (they are used at the next boot or login-screen start)."
    else say "The installed login screen already matches this folder."; fi
    # an older install started cage directly (no tap-to-click on the touchpad): switch to greeter-compositor
    if grep -q "$MARK" "$CONF" 2>/dev/null && ! grep -q 'greeter-compositor' "$CONF"; then
      write_conf && say "Login screen now starts through greeter-compositor (tap-to-click), from the next login screen start."
    fi
    # an older install started cage without the machine's keyboard (it then types a US layout): add it
    if grep -q "$MARK" "$CONF" 2>/dev/null && ! grep -q 'XKB_DEFAULT_LAYOUT=' "$CONF" && [ -n "$(kb_env)" ]; then
      write_conf && say "Login screen keyboard added to $CONF ($(kb_env | sed 's/^ *//')): the password is typed on your layout from the next login screen start."
    fi ;;
  doctor)        # re-check the seat and PAM (the \"[libseat] could not connect to socket /run/seatd.sock\" login failure) and repair them
    [ "$(id -u)" -ne 0 ] || die "run this as your own user (it asks for sudo)."
    seat_fix
    # greetd and the tty1 auto-login of the lock-screen login both want tty1: with both set, the session opens and dies at once
    if grep -q "$MARK" "$CONF" 2>/dev/null; then
      if [ -f "$GETTY" ]; then
        say "tty1 auto-login was still set next to greetd (they fight over tty1, and the session dies): removing the auto-login."
        as_root rm -f "$GETTY"; as_root rmdir "$(dirname "$GETTY")" 2>/dev/null; as_root systemctl daemon-reload
      fi
      [ -x "$here/user-setup.sh" ] && "$here/user-setup.sh" login-remove >/dev/null 2>&1
      rm -f "$HOME/.cache/island/lock-on-start"
    fi
    say ""
    say "Login screen checks:"
    for b in greetd cage quickshell; do have "$b" && say "  $b: installed" || say "  $b: MISSING (the login screen cannot start without it)"; done
    getent passwd greeter >/dev/null && say "  greeter user: present" || say "  greeter user: MISSING (greetd runs the login screen as this user)"
    grep -q "$MARK" "$CONF" 2>/dev/null && say "  /etc/greetd/config.toml: Halcyon's" || say "  /etc/greetd/config.toml: NOT Halcyon's (run: $0 install)"
    systemctl is-enabled greetd.service >/dev/null 2>&1 && say "  greetd.service: enabled" || say "  greetd.service: NOT enabled (run: $0 install)"
    [ "$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service 2>/dev/null)" = greetd ] \
      && say "  display-manager.service: greetd" || say "  display-manager.service: not greetd (another login manager will start at boot)"
    if [ ! -f "$SHARE/shell.qml" ]; then say "  login screen files: MISSING in $SHARE (run: $0 install)"
    elif share_stale; then say "  login screen files: OUT OF DATE (an older copy was installed): updating them now"; share_refresh && say "  updated."
    else say "  login screen files: current"; fi
    [ -s "$VAR/theme.json" ] && say "  theme: synced $(date -r "$VAR/theme.json" '+%F %T')" || say "  theme: never synced (run: $0 sync)"
    [ -x /usr/local/bin/start-halcyon ] && say "  start-halcyon: present" || say "  start-halcyon: MISSING (the Halcyon session has nothing to start: run ./install.sh)"
    [ -f /usr/share/wayland-sessions/halcyon.desktop ] && say "  Halcyon session file: present" || say "  Halcyon session file: MISSING (run ./install.sh)"
    [ -x "$SHARE/halcyon-session" ] && say "  halcyon-session wrapper: present" || say "  halcyon-session wrapper: MISSING or not executable in $SHARE (run: $0 refresh): every login would end at once"
    if grep -E 'Greetd\.launch' "$SRC/shell.qml" 2>/dev/null | grep -q -- '"-c"'; then
      say "  greeter: Greetd.launch passes a shell script as ONE argument (greetd splits it at spaces and the session dies at once): update Halcyon"
    fi
    say ""
    say "What greetd printed during this boot (the login screen's own errors are here):"
    as_root journalctl -b -u greetd.service --no-pager -n 30 2>/dev/null | sed 's/^/  | /' || true
    say ""
    say "What the last login-screen session wrote (~/.cache/island/launch.log, keyboard-compiler noise left out):"
    lg="$HOME/.cache/island/launch.log"
    if [ -s "$lg" ]; then
      ln="$(grep -n "started by the login manager" "$lg" | tail -n1 | cut -d: -f1)"
      if [ -n "$ln" ]; then
        say "  (from the last login-manager start, line $ln of the log)"
        tail -n +"$((ln > 1 ? ln - 1 : 1))" "$lg" | grep -v -E "xkbcomp|^> |Using 0, ignoring|Using last definition|got an event from hyprland" | head -n 80 | sed 's/^/  | /'
      else
        say "  (no login-manager start is recorded: the session never reached launch/halcyon.sh, or the log is from a tty start; its last lines:)"
        grep -v -E "xkbcomp|^> |Using 0, ignoring|Using last definition|got an event from hyprland" "$lg" | tail -n 20 | sed 's/^/  | /'
      fi
      say "  log last written: $(date -r "$lg" '+%F %T')"
    else say "  (empty: the session never reached launch/halcyon.sh)"; fi
    say "How the last session started from the login screen ended (~/.cache/island/greeter-session.log; written by the login screen's session wrapper):"
    gs="$HOME/.cache/island/greeter-session.log"
    if [ -s "$gs" ]; then tail -n 14 "$gs" | sed 's/^/  | /'; say "  log last written: $(date -r "$gs" '+%F %T')"
    else say "  (nothing yet: either no login was tried since this was installed, or the session died BEFORE its first line, i.e. while greetd sourced /etc/profile or ~/.profile, or in PAM)"; fi
    say "Hyprland crash reports: $(ls -t "$HOME"/.cache/hyprland/hyprlandCrashReport*.txt 2>/dev/null | head -n3 | tr '\n' ' ')"
    say ""
    say "logind session type of your last login: $(loginctl show-session "$XDG_SESSION_ID" -p Type -p Active -p Remote 2>/dev/null | tr '\n' ' ')"
    say "Reboot (or log out and in) once, then try the login screen again." ;;
  fingerprint)   # fingerprint on|off|status: pam_fprintd first in greetd's PAM stack; the login screen notices it by itself
    pam=/etc/pam.d/greetd; tag="# halcyon-fingerprint"
    pline="auth       sufficient   pam_fprintd.so max-tries=2 timeout=10 $tag"
    case "${2:-status}" in
      on)
        [ "$(id -u)" -ne 0 ] || die "run this as your own user (it asks for sudo)."
        [ -f "$pam" ] || die "$pam does not exist (greetd is not installed: run $0 install first)."
        if ! have fprintd-enroll; then
          if have pacman; then say "Installing: fprintd"; as_root pacman -S --needed --noconfirm fprintd || die "pacman could not install fprintd"
          elif have dnf; then say "Installing: fprintd"; as_root dnf install -y fprintd fprintd-pam || die "dnf could not install fprintd"
          else die "install fprintd first (then enrol a finger: fprintd-enroll)."; fi
        fi
        if grep -q "$tag" "$pam"; then say "Fingerprint login is already on."
        else
          [ -e "$pam.halcyon-fp-bak" ] || as_root cp -a "$pam" "$pam.halcyon-fp-bak"
          tmp="$(mktemp)" || die "no temporary file"
          awk -v line="$pline" '!d && $1 == "auth" { print line; d = 1 } { print }' "$pam" > "$tmp"
          grep -q "$tag" "$tmp" || printf '%s\n' "$pline" >> "$tmp"
          as_root install -m 644 -o root -g root "$tmp" "$pam" || { rm -f "$tmp"; die "could not write $pam"; }
          rm -f "$tmp"
          say "Fingerprint login is on: the login screen lets the reader listen, and the password stays the fallback."
        fi
        if have fprintd-list && fprintd-list "$(id -un)" 2>/dev/null | grep -qi 'finger'; then say "  a finger is enrolled for $(id -un)."
        else say "  no finger is enrolled for $(id -un) yet: run  fprintd-enroll  (each user enrols their own)."; fi
        say "  note: a fingerprint login does not unlock a password keyring (gnome-keyring, kwallet): that asks for the password later."
        say "  take it off again with:  $0 fingerprint off   (a backup of the PAM file is $pam.halcyon-fp-bak)" ;;
      off)
        [ "$(id -u)" -ne 0 ] || die "run this as your own user (it asks for sudo)."
        if [ -f "$pam" ] && grep -q "$tag" "$pam"; then
          tmp="$(mktemp)" || die "no temporary file"
          grep -v "$tag" "$pam" > "$tmp"
          as_root install -m 644 -o root -g root "$tmp" "$pam" || { rm -f "$tmp"; die "could not write $pam"; }
          rm -f "$tmp"; say "Fingerprint login is off."
        else say "Fingerprint login was not on."; fi ;;
      status)
        if [ -f "$pam" ] && grep -Eq '^[[:space:]]*auth[[:space:]]+[^#]*pam_fprintd\.so' "$pam"; then say "fingerprint:    on (pam_fprintd is in $pam)"
        else say "fingerprint:    off"; fi
        have fprintd-enroll && say "fprintd:        installed" || say "fprintd:        missing" ;;
      *) die "fingerprint on|off|status" ;;
    esac ;;
  keyboard)      # keyboard [LAYOUT [VARIANT [OPTIONS]]]: what the password is typed on at the login screen
    [ "$(id -u)" -ne 0 ] || die "run this as your own user (it asks for sudo)."
    grep -q "$MARK" "$CONF" 2>/dev/null || die "the Halcyon login screen is not set up (run: $0 install)."
    if [ -n "${2:-}" ]; then
      for a in "${2:-}" "${3:-}" "${4:-}"; do case "$a" in *[!A-Za-z0-9_:,-]*) die "only letters, digits and , - _ : are allowed (example: $0 keyboard us,de \"\" grp:alt_shift_toggle)" ;; esac; done
      as_root install -d -m 755 /etc/greetd
      printf '%s|%s|%s\n' "$2" "${3:-}" "${4:-}" | as_root tee "$KBFILE" >/dev/null
      say "Login screen keyboard: layout $2${3:+, variant $3}${4:+, options $4}"
    else
      as_root rm -f "$KBFILE"
      say "Login screen keyboard: following the system's (localectl)."
    fi
    write_conf || die "could not write $CONF"
    say "  [$(kb_env | sed 's/^ *//')]"
    say "Takes effect the next time the login screen starts (next boot, or log out)." ;;
  lockmode)      # lockmode login|lock: what the lock screen / wake-from-sleep looks like (Settings > Power & lock). No root needed.
    case "${2:-}" in login|lock) ;; *) die "lockmode login|lock" ;; esac
    python3 - "$2" <<'PY2'
import json, os, sys
f = os.path.expanduser("~/.local/state/island/settings.json")
try: d = json.load(open(f))
except Exception: d = {}
d.setdefault("opt", {})["lockMode"] = sys.argv[1]
os.makedirs(os.path.dirname(f), exist_ok=True)
open(f, "w").write(json.dumps(d) + "\n")
PY2
    quickshell ipc -p "$RICE/quickshell/island" call island reloadSettings >/dev/null 2>&1 || true
    say "Lock screen style: $2 (the running island picks it up after a reload: Settings > Reload, or log in again)." ;;
  apply)         # apply login|greeter: what happens at boot. Reads the choice from the island's settings (opt.loginMode) unless given.
    mode="${2:-}"
    [ -n "$mode" ] || mode="$(python3 -c "import json,os;print((json.load(open(os.path.expanduser('~/.local/state/island/settings.json'))).get('opt') or {}).get('loginMode','keep'))" 2>/dev/null)"
    case "$mode" in
      greeter) exec "$0" install ;;
      lock)
        [ "$(id -u)" -ne 0 ] || die "run this as your own user."
        [ -f "$SHARE/shell.qml" ] && "$0" remove
        [ -x "$here/user-setup.sh" ] || die "user-setup.sh not found."
        "$here/user-setup.sh" login-add || die "your login shell is not bash, zsh or fish, so auto-login was NOT set up."
        as_root install -d -m 755 "$(dirname "$GETTY")"
        sed "s|@USER@|$(id -un)|g" <<'GETTYEOF' | as_root tee "$GETTY" >/dev/null
# Written by Halcyon: tty1 logs @USER@ in by itself; the profile then starts Halcyon with the lock screen on (launch/halcyon-login.sh).
# Remove with ./install.sh --remove-lock-login
[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \\u' --noclear --noissue --nohints --skip-login --nonewline --autologin @USER@ - $TERM
TTYReset=no
TTYVTDisallocate=no
GETTYEOF
        as_root systemctl daemon-reload
        say "Auto-login + lock screen is set for the next boot." ;;
      keep|"") say "Nothing to apply (the choice is 'keep')." ;;
      *) die "apply greeter|lock" ;;
    esac ;;
  sync) sync_theme "${2:-}" ;;
  user-finish)   # (used by install) the per-user part, run as the owner
    [ -x "$here/user-setup.sh" ] && "$here/user-setup.sh" login-remove >/dev/null 2>&1
    rm -f "$HOME/.cache/island/lock-on-start"
    user_units
    sync_theme ;;
  preview)
    have quickshell || die "quickshell is not installed."
    sync_theme --quiet
    d="$(mktemp -d)" && stage "$d" || die "could not stage the greeter files"
    say "Preview: type  preview  and press Enter to close it."
    HALCYON_GREETER_PREVIEW=1 HALCYON_GREETER_DIR="$VAR" quickshell -p "$d"; rm -rf "$d" ;;
  status)
    say "greetd:         $(have greetd && echo installed || echo missing)    cage: $(have cage && echo installed || echo missing)"
    say "greeter files:  $([ -f "$SHARE/shell.qml" ] && echo "$SHARE" || echo missing)"
    if [ -f "$SHARE/shell.qml" ]; then if share_stale; then say "installed copy: OUT OF DATE (run: $0 refresh)"; else say "installed copy: current"; fi; fi
    say "config:         $(grep -q "$MARK" "$CONF" 2>/dev/null && echo "Halcyon's" || echo "not Halcyon's")"
    say "enabled:        $(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" 2>/dev/null)"
    say "previous DM:    $(cat "$VAR/previous-dm" 2>/dev/null || echo none)"
    say "lockout:        $(grep -qs pam_faillock /etc/pam.d/system-auth /etc/pam.d/system-login /etc/pam.d/greetd 2>/dev/null && echo "pam_faillock active (locks after repeated misses)" || echo "no pam_faillock found (only the greeter's own slow-down applies)")"
    say "fingerprint:    $(grep -Eqs '^[[:space:]]*auth[[:space:]]+[^#]*pam_fprintd\.so' /etc/pam.d/greetd && echo "on (halcyon-greeter.sh fingerprint off to remove)" || echo "off (halcyon-greeter.sh fingerprint on)")"
    say "keyboard:       $(sed -n 's/.*XKB_DEFAULT_LAYOUT=\([A-Za-z0-9_,-]*\).*/\1/p' "$CONF" 2>/dev/null | head -n 1 | grep . || echo "not set: cage types a US layout (halcyon-greeter.sh keyboard)")"
    say "theme synced:   $([ -s "$VAR/theme.json" ] && date -r "$VAR/theme.json" '+%F %T' || echo never)" ;;
  remove)
    [ "$(id -u)" -ne 0 ] || die "run this as your own user (it asks for sudo), not as root."
    prev="$(cat "$VAR/previous-dm" 2>/dev/null)"
    if grep -q "$MARK" "$CONF" 2>/dev/null; then
      if [ -e "$CONF.halcyon-bak" ]; then as_root mv -f "$CONF.halcyon-bak" "$CONF"; else as_root rm -f "$CONF"; fi
    fi
    as_root systemctl disable greetd.service >/dev/null 2>&1
    if [ -n "$prev" ] && [ -e "/usr/lib/systemd/system/$prev.service" -o -e "/etc/systemd/system/$prev.service" ]; then
      as_root systemctl enable --force "$prev.service" >/dev/null 2>&1 && say "Your old login manager ($prev) is enabled again."
    else say "No earlier login manager: you get a text console. Start Halcyon with start-halcyon, or run ./install.sh --lock-login."; fi
    systemctl --user disable --now halcyon-greeter-sync.path >/dev/null 2>&1
    rm -f "$HOME/.config/systemd/user/halcyon-greeter-sync."{service,path}; systemctl --user daemon-reload 2>/dev/null
    as_root rm -rf "$SHARE" "$VAR"; as_root rm -f "$KBFILE"
    say "Removed. (greetd and cage packages are left installed.) Takes effect at the next boot." ;;
  -h|--help|"") sed -n 2,19p "$0" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command $1 (install | refresh | apply | lockmode | fingerprint | keyboard | doctor | sync | preview | status | remove)" ;;
esac
