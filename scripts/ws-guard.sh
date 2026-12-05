#!/usr/bin/env bash
# Stops a popup (launcher, notes, Settings ...) that is closed on another workspace from pulling you back to the workspace it was
# opened on: `hal ws-guard` watches Hyprland and puts you right again. Off with:  echo 0 > ~/.local/state/island/ws-guard   (1 = on again)
hal="$(dirname "$(readlink -f "$0")")/../bin/hal"; [ -x "$hal" ] || hal="$HOME/.config/Halcyon/bin/hal"
[ -x "$hal" ] || exit 0
exec "$hal" ws-guard
