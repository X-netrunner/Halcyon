#!/usr/bin/env bash
# net-route.sh : what the 30 s timer runs. Costs one tiny bash process while the feature is off (no Python is started).
f="$HOME/.local/state/island/settings.json"; s="$HOME/.local/state/island/net-route.json"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if grep -qE '"netRoute" *: *"(balance|smart)"|"netRouteWifi" *: *true' "$f" 2>/dev/null \
   || grep -qE '"plan": *\["(ecmp|single)"' "$s" 2>/dev/null; then     # on, or just switched off with a route of ours still in place (python removes it)
  exec python3 "$here/net-route.py" tick
fi
exit 0
