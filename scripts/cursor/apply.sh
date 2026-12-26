#!/usr/bin/env bash
# ./apply.sh [accent-hex] [size] [--tilt]
cd "$(dirname "$(readlink -f "$0")")"
a=${1:-#8ab4f8}; a="#${a#\#}"
python3 cursortheme.py build "{\"size\":${2:-24},\"colours\":{\"body\":\"$a\",\"ink\":\"#111318\"}}" || exit 1
hyprctl setcursor halcyon-cursors "${2:-24}"
if [[ ${3:-} == --tilt ]]; then
  ./cursor-plugin.sh build && ./cursor-plugin.sh load &&
  hyprctl eval 'hl.config({ plugin = { dynamic_cursors = { enabled = true, mode = "tilt" } } })'
fi
