#!/usr/bin/env bash
# set-profile.sh <power-saver|balanced|performance>
# What the island runs when you pick Battery saver / Balanced / Performance by hand.
#   1. stops the Auto daemon (it would put its own profile back every 15 s)
#   2. Gaming mode: halcyon-tune wrote performance straight into the CPU / ASUS fan settings, behind power-profiles-daemon's back,
#      so a lower profile picked now would only change the label. Picking anything below Performance hands those back first.
#   3. sets the profile (and the vendor profile on ASUS, where asusd keeps a separate one per power source)
#   4. watches for about 6 minutes (long enough to outlast a charger being plugged in or out, which asusd / sysmode / TLP react to):
#      if something puts another profile back, it is set again AND the log says who did it
#      (~/.local/state/island/profile.log: send it if the profile still jumps back)
p="${1:-}"
case "$p" in power-saver|balanced|performance) ;; *) echo "usage: set-profile.sh power-saver|balanced|performance" >&2; exit 2 ;; esac
state="$HOME/.local/state/island"; mkdir -p "$state"; log="$state/profile.log"
say() { printf '%s %s\n' "$(date +%T)" "$*" >> "$log"; }
[ "$(wc -l < "$log" 2>/dev/null || echo 0)" -gt 200 ] && tail -n 100 "$log" > "$log.new" && mv "$log.new" "$log"

# the pick is the user's and final: written down so the Auto daemon and anything else can see who decided
printf '%s %s\n' "$p" "$(date +%s)" > "$state/power-pick" 2>/dev/null
say "pick $p (gaming: $([ -f /dev/shm/halcyon-gamemode ] && echo on || echo off))"
timeout 6 systemctl --user stop power-manager.service 2>/dev/null

if [ -f /dev/shm/halcyon-gamemode ] && [ "$p" != performance ]; then
  timeout 8 sudo -n /usr/local/bin/halcyon-tune game-off 2>/dev/null && say "gaming overrides handed back (CPU / fan / GPU)"
fi

vendor=""
if command -v asusctl >/dev/null 2>&1 && systemctl is-active --quiet asusd.service 2>/dev/null; then
  case "$p" in power-saver) vendor=Quiet ;; balanced) vendor=Balanced ;; performance) vendor=Performance ;; esac
fi
apply() { timeout 5 powerprofilesctl set "$p" 2>/dev/null; [ -n "$vendor" ] && timeout 5 asusctl profile set "$vendor" >/dev/null 2>&1; }
apply

# the watcher: detached, ends by itself
(
  for t in 1 2 5 10 20 40 60 90 120; do
    sleep "$t"
    now=$(powerprofilesctl get 2>/dev/null)
    if [ -n "$now" ] && [ "$now" != "$p" ]; then
      say "CHANGED to $now by something else, setting $p again"
      {
        systemctl --user is-active power-manager.service 2>/dev/null | sed 's/^/  power-manager: /'
        systemctl is-active asusd.service tlp.service auto-cpufreq.service tuned.service 2>/dev/null | sed 's/^/  /'
        journalctl -b --since "-1 min" -u power-profiles-daemon -u asusd --no-pager -q 2>/dev/null | tail -n 8 | sed 's/^/  /'
      } >> "$log"
      apply
    fi
  done
) >/dev/null 2>&1 </dev/null &
disown 2>/dev/null
exit 0
