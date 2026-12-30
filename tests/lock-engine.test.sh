#!/usr/bin/env bash
# scripts/lock.sh: the one-word file ~/.cache/island/lock-engine picks hyprlock or the island's own lock screen.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/.cache/island" "$T/bin" "$T/home/.config/Halcyon"
printf '#!/bin/sh\necho hyprlock >> "%s/calls"\n' "$T" > "$T/bin/hyprlock"
printf '#!/bin/sh\necho island >> "%s/calls"\n' "$T" > "$T/bin/quickshell"
chmod +x "$T/bin/"*
# only the tools lock.sh needs, so a hyprlock or quickshell installed on this computer cannot answer for the stubs
mkdir "$T/sys"; for c in bash sh cat dirname readlink timeout pidof; do ln -s "$(command -v "$c")" "$T/sys/$c"; done
run() { : > "$T/calls"; HOME="$T/home" PATH="$T/bin:$T/sys" bash scripts/lock.sh >/dev/null 2>&1 || true; cat "$T/calls"; }
[ "$(run)" = "island" ] || { echo "lock-engine: no file should lock with the island"; exit 1; }
echo halcyon > "$T/home/.cache/island/lock-engine"; [ "$(run)" = "island" ] || { echo "lock-engine: halcyon"; exit 1; }
echo hyprlock > "$T/home/.cache/island/lock-engine"; [ "$(run)" = "hyprlock" ] || { echo "lock-engine: hyprlock"; exit 1; }
rm "$T/bin/hyprlock"; [ "$(run)" = "island" ] || { echo "lock-engine: hyprlock chosen but not installed must fall back"; exit 1; }
echo "lock-engine: ok"
