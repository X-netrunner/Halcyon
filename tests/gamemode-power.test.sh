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
rm -f "$state"
[ "$fails" -eq 0 ] && echo "gamemode-power: all passed" || exit 1
