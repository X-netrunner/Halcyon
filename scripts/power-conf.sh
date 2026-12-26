#!/usr/bin/env bash
# The settings of the Auto power manager (src/power-manager), kept in ~/.config/Halcyon/power.conf as `key = value` lines.
# The daemon notices the file change by itself; nothing needs restarting.
#   power-conf.sh dump            the file as JSON (what Settings shows)
#   power-conf.sh set KEY VALUE   change one line, keep the others and the comments
#   power-conf.sh reset           back to the built-in defaults (empties the file)
set -euo pipefail
conf="${HALCYON_POWER_CONF:-$HOME/.config/Halcyon/power.conf}"
mkdir -p "$(dirname "$conf")"

case "${1:-}" in
  dump)
    [[ -f $conf ]] || { echo '{}'; exit 0; }
    awk -F= '
      { sub(/#.*/, ""); gsub(/^[ \t]+|[ \t]+$/, "", $1); gsub(/^[ \t]+|[ \t]+$/, "", $2) }
      $1 ~ /^[a-z_]+$/ && $2 ~ /^[0-9.]+$/ { printf "%s\"%s\":%s", (n++ ? "," : "{"), $1, $2 }
      END { print (n ? "}" : "{}") }' "$conf"
    ;;
  set)
    key="${2:?key}"; val="${3:?value}"
    [[ $key =~ ^[a-z_]+$ && $val =~ ^[0-9]+(\.[0-9]+)?$ ]] || { echo "bad key or value" >&2; exit 2; }
    touch "$conf"
    tmp="$conf.tmp.$$"
    awk -v k="$key" -v v="$val" -F= '
      { line = $0; sub(/#.*/, "", line); split(line, p, "="); gsub(/^[ \t]+|[ \t]+$/, "", p[1]) }
      p[1] == k { if (!done) { print k " = " v; done = 1 } next }
      { print }
      END { if (!done) print k " = " v }' "$conf" > "$tmp"
    mv "$tmp" "$conf"
    ;;
  reset)
    : > "$conf"
    ;;
  *)
    echo "usage: ${0##*/} dump | set KEY VALUE | reset" >&2; exit 2 ;;
esac
