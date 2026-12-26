#!/usr/bin/env bash
# scripts/power-conf.sh: set keeps other lines and comments, dump gives JSON, bad input is refused, reset empties.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
export HALCYON_POWER_CONF="$(mktemp)"
printf '# mine\ncpu_heavy = 50\n' > "$HALCYON_POWER_CONF"
"$here/scripts/power-conf.sh" set low_battery 30
"$here/scripts/power-conf.sh" set cpu_heavy 60
grep -q '^# mine$' "$HALCYON_POWER_CONF" || { echo "FAIL comment lost"; exit 1; }
[[ $("$here/scripts/power-conf.sh" dump) == '{"cpu_heavy":60,"low_battery":30}' ]] || { echo "FAIL dump"; exit 1; }
if "$here/scripts/power-conf.sh" set 'bad key' 1 2>/dev/null; then echo "FAIL accepted a bad key"; exit 1; fi
"$here/scripts/power-conf.sh" reset
[[ $("$here/scripts/power-conf.sh" dump) == '{}' ]] || { echo "FAIL reset"; exit 1; }
echo "ok   power-conf.sh: set, dump, refuse, reset"
