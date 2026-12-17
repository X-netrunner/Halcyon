#!/usr/bin/env bash
# island-shots.sh: start a throw-away island in a nested Hyprland, open each window in turn, save one screenshot of each.
# Run it after a change to see every window without touching your own session (so the "untested on screen" notes can go).
#   island-shots.sh [--out DIR] [--only a,b,c] [--baseline DIR] [--list]
#   --out DIR       where the pictures go (default ./island-shots)
#   --only a,b,c    just these windows (names from --list)
#   --baseline DIR  also compare each picture with the one of the same name in DIR (needs ImageMagick) and mark the ones that changed
# Needs: Hyprland (it runs nested inside your session), quickshell, grim. Nothing in your own session is touched.
set -u
here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
RICE="${HALCYON_DIR:-$(dirname "$here")}"
OUT="./island-shots"; ONLY=""; BASE=""; LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="$2"; shift ;;  --only) ONLY="$2"; shift ;;  --baseline) BASE="$2"; shift ;;  --list) LIST=1 ;;
    -h|--help) sed -n 2,9p "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac; shift
done
# name:launcher-command-id (the ids of `>` in the launcher / `quickshell ipc call island command ID`); add a line to cover a new window
WINDOWS="settings:settings gallery:wallgallery builders:builder desktop-editor:desktopedit startup-view:startupview power:power calendar:calendar tour:tour security:security-overview version-center:versions-open"
if [ "$LIST" = 1 ]; then for w in $WINDOWS; do echo "${w%%:*}"; done; exit 0; fi
for t in Hyprland quickshell grim; do command -v "$t" >/dev/null || { echo "island-shots: $t is not installed" >&2; exit 1; }; done
[ -n "${WAYLAND_DISPLAY:-}" ] || { echo "island-shots: run this inside a Wayland session (the test island opens in a window)" >&2; exit 1; }

mkdir -p "$OUT"; run="$(mktemp -d /tmp/halcyon-shots.XXXXXX)"; chmod 700 "$run"
pids=""; cleanup() { for p in $pids; do kill "$p" 2>/dev/null; done; rm -rf "$run"; }; trap cleanup EXIT INT TERM
outer_rt="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"; outer_wl="$WAYLAND_DISPLAY"

# 1. a nested Hyprland with its own runtime dir (so it cannot clash with your session), inside the current one
( export XDG_RUNTIME_DIR="$run" HYPRLAND_CONFIG="$RICE/hyprland.lua"
  ln -s "$outer_rt/$outer_wl" "$run/$outer_wl" 2>/dev/null          # it draws into your compositor as one window
  exec Hyprland ) >"$run/hypr.log" 2>&1 &
pids="$pids $!"
nested=""; for _ in $(seq 1 100); do nested="$(ls "$run" 2>/dev/null | grep '^wayland-[0-9]*$' | grep -v "^$outer_wl$" | head -n1)"; [ -n "$nested" ] && [ -S "$run/$nested" ] && break; nested=""; sleep 0.2; done
[ -n "$nested" ] || { echo "island-shots: the nested Hyprland did not start (see $run/hypr.log)" >&2; cat "$run/hypr.log" | tail -5 >&2; exit 1; }
export XDG_RUNTIME_DIR="$run" WAYLAND_DISPLAY="$nested"

# 2. the island on it
HALCYON_DIR="$RICE" bash "$RICE/scripts/start-shell.sh" island >/dev/null 2>&1 &
pids="$pids $!"
for _ in $(seq 1 60); do quickshell ipc -p "$RICE/quickshell/island" call island home >/dev/null 2>&1 && break; sleep 0.5; done
quickshell ipc -p "$RICE/quickshell/island" call island home >/dev/null 2>&1 || { echo "island-shots: the island did not load. Last log lines:" >&2; tail -n 8 "$HOME/.cache/island/quickshell-island.log" >&2; exit 1; }
sleep 2

# 3. one picture per window: open, wait for its animation, capture, open again to close
ipc() { quickshell ipc -p "$RICE/quickshell/island" call island command "$1" >/dev/null 2>&1; }
n=0; shots=0; changed=0
for w in $WINDOWS; do
  name="${w%%:*}"; id="${w#*:}"
  [ -n "$ONLY" ] && case ",$ONLY," in *",$name,"*) ;; *) continue ;; esac
  n=$((n + 1)); f="$OUT/$(printf '%02d' "$n")-$name.png"
  ipc "$id"; sleep 1.5
  if grim "$f" 2>/dev/null; then shots=$((shots + 1)); mark=""
    if [ -n "$BASE" ] && command -v compare >/dev/null && [ -f "$BASE/$(basename "$f")" ]; then
      d="$(compare -metric AE "$f" "$BASE/$(basename "$f")" null: 2>&1 | head -c 20)"; [ "${d:-0}" != 0 ] && { mark="  (changed: $d pixels)"; changed=$((changed + 1)); }
    fi
    echo "  $f$mark"
  else echo "  $name: grim could not take the picture" >&2; fi
  ipc "$id"; sleep 0.5
done
echo "island-shots: $shots picture(s) in $OUT${BASE:+, $changed changed against $BASE}"
bad="$(grep -iE 'is not a type|unavailable|expected token' "$HOME/.cache/island/quickshell-island.log" 2>/dev/null | tail -n 3)"
[ -n "$bad" ] && { echo "island-shots: the island logged load errors:" >&2; printf '%s\n' "$bad" >&2; exit 1; }
exit 0
