#!/usr/bin/env bash
# graphical installer (needs quickshell and a Wayland session); falls back to the terminal one
cd "$(dirname "$(readlink -f "$0")")"
if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v qs >/dev/null; then exec qs -p installer/installer.qml; fi
exec ./install.sh "$@"
