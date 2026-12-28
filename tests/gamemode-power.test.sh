#!/usr/bin/env bash
# Gaming mode must not fight the user's power choice (scripts/gamemode.sh `off`): the profile from before is put back only when
# "performance" (what Gaming mode set) is still on and Auto is not running. A Battery saver / Balanced / Auto picked meanwhile stays.
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home"
log="$tmp/calls.log"
cat > "$tmp/bin/powerprofilesctl" <<EOF
#!/bin/sh
if [ "\$1" = get ]; then cat "$tmp/current"; else echo "set \$2" >> "$log"; echo "\$2" > "$tmp/current"; fi
EOF
cat > "$tmp/bin/systemctl" <<EOF
#!/bin/sh
case "\$*" in
  *is-active*power-manager*) [ -f "$tmp/auto-running" ] ;;
  *start*power-manager*) echo "start power-manager" >> "$log" ;;
  *) exit 1 ;;
esac
EOF
for c in hyprctl notify-send quickshell sudo renice asusctl; do printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/$c"; done
chmod +x "$tmp/bin/"*
state="$tmp/gamemode-state"; export HALCYON_GAMEMODE_STATE="$state"     # never the real /dev/shm file: this must be safe to run while Gaming mode is on
fails=0
run_off() {   # run_off CURRENT_PROFILE AUTO_RUNNING(yes|no)
  : > "$log"; echo "$1" > "$tmp/current"; rm -f "$tmp/auto-running"; [ "$2" = yes ] && : > "$tmp/auto-running"
  printf 'profile=power-saver\nauto=yes\ncaf=no\ndnd=no\nstopped=\nnvpm=\ngmd=yes\nasus_prof=\nthrottled_pids=\n' > "$state"
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" bash "$here/scripts/gamemode.sh" off >/dev/null 2>&1
}
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: wanted [$2] got [$3]"; fails=$((fails+1)); fi; }
run_off performance no;  check "still performance: the old profile and Auto come back" "set power-saver|start power-manager" "$(paste -sd'|' "$log")"
run_off power-saver no;  check "user picked Battery saver meanwhile: nothing is touched" "" "$(paste -sd'|' "$log")"
run_off balanced no;     check "user picked Balanced meanwhile: nothing is touched" "" "$(paste -sd'|' "$log")"
run_off performance yes; check "user turned Auto on meanwhile: nothing is touched" "" "$(paste -sd'|' "$log")"
# ---- on battery: Gaming mode stops at Balanced unless the user chose Performance himself
ps="$tmp/ps"; mkdir -p "$ps/BAT0"; export HALCYON_POWER_SUPPLY="$ps" HALCYON_GAMEMODE_POLL=0.2
gm() { HOME="$tmp/home" PATH="$tmp/bin:$PATH" bash "$here/scripts/gamemode.sh" "$1" >/dev/null 2>&1; }
start() {   # start PROFILE AUTO(yes|no) BATTERY_STATUS
  rm -f "$state" "$tmp/auto-running" "$tmp/home/.local/state/island/power-pick"; sleep 0.4
  echo "$1" > "$tmp/current"; [ "$2" = yes ] && : > "$tmp/auto-running"; echo "$3" > "$ps/BAT0/status"; : > "$log"
  gm on; rm -f "$tmp/auto-running"
}
now() { cat "$tmp/current"; }
start balanced yes Discharging;    check "battery: Gaming mode stays at balanced" balanced "$(now)"
: > "$log"; gm off;                check "battery: Gaming mode off gives Auto back" "set balanced|start power-manager" "$(paste -sd'|' "$log")"
start performance no Discharging;  check "battery: user's own performance stays" performance "$(now)"; gm off
start performance yes Discharging; check "battery: Auto's performance is capped" balanced "$(now)"; gm off
start balanced no Charging;        check "charger: performance" performance "$(now)"
echo Discharging > "$ps/BAT0/status"; sleep 1; check "unplugged mid-game: balanced" balanced "$(now)"
echo Charging > "$ps/BAT0/status";    sleep 1; check "plugged back: performance" performance "$(now)"
mkdir -p "$tmp/home/.local/state/island"; echo "performance $(date +%s)" > "$tmp/home/.local/state/island/power-pick"
echo Discharging > "$ps/BAT0/status"; sleep 1; check "unplugged after picking performance: kept" performance "$(now)"; gm off
rm -f "$state"
[ "$fails" -eq 0 ] && echo "gamemode-power: all passed" || exit 1
