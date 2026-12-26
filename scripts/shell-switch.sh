#!/usr/bin/env bash
# halcyon | lucid : stop the running shell and start the other one.
# Lucid is expected at its own install path, ~/.config/quickshell (see Lucid's install.sh).
set -euo pipefail
here="$(dirname "$(readlink -f "$0")")"
halcyon_dir="${HALCYON_SHELL_DIR:-$HOME/.config/Halcyon/quickshell/island}"

case "${1:-}" in
  halcyon) start=(qs -p "$halcyon_dir") ;;
  lucid)
    [[ -f $HOME/.config/quickshell/shell.qml ]] || { echo "Lucid is not installed at ~/.config/quickshell" >&2; exit 1; }
    node "$here/lucid-bar-sync.js" || true   # same bar elements as the builder
    start=(qs) ;;
  *) echo "usage: ${0##*/} halcyon|lucid" >&2; exit 2 ;;
esac

pkill -x quickshell || pkill -x qs || true
sleep 0.4
setsid "${start[@]}" >/dev/null 2>&1 &
