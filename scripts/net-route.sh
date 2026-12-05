#!/usr/bin/env bash
# net-route.sh [event] : what the 30 s timer runs (halcyon-netroute.timer), and with "event" what NetworkManager's dispatcher starts the moment a
# link comes up, goes down, gets a new address or loses / regains the internet (halcyon-netroute-event.service, scripts/halcyon-netroute-dispatcher).
# Costs one tiny bash process while the feature is off (no Python is started).
state="$HOME/.local/state/island"; f="$state/settings.json"; s="$state/net-route.json"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
grep -qE '"netRoute" *: *"(balance|smart)"|"netRouteWifi" *: *true' "$f" 2>/dev/null \
   || grep -qE '"plan": *\["(ecmp|single)"' "$s" 2>/dev/null \
   || exit 0                    # off, and no route of ours left in place (python removes it when it was just switched off)
mkdir -p "$state"
exec 9>"$state/net-route.lock"
command -v flock >/dev/null 2>&1 && flock -w 90 9       # one look at a time: the timer and an event never run side by side
if [ "$1" = event ]; then
  stamp=/run/halcyon-netroute/event                       # the dispatcher touches it for every event
  for _ in 1 2 3; do
    before="$(stat -c %y "$stamp" 2>/dev/null)"
    sleep 0.8                                             # a link coming up sends a few events in a row: look once, after the last of them
    python3 "$here/net-route.py" tick --event
    [ "$(stat -c %y "$stamp" 2>/dev/null)" = "$before" ] && break     # nothing new arrived while looking
  done
else
  exec python3 "$here/net-route.py" tick
fi
