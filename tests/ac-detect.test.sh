#!/usr/bin/env bash
# sysmode's on_ac_power must not be fooled by a USB-C port that says online=1 while the laptop runs on battery.
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
eval "$(awk '/^on_ac_power\(\) \{/,/^}/' "$here/sysmode/sysmode")"
export HALCYON_PS_DIR="$tmp/ps"
fails=0
mk() { mkdir -p "$tmp/ps/$1"; printf '%s\n' "$2" > "$tmp/ps/$1/type"; shift 2; for kv in "$@"; do printf '%s\n' "${kv#*=}" > "$tmp/ps/${kv%%=*}"; done; }
case_() {   # case_ NAME EXPECT(ac|bat)  (reads the tree built by the caller)
  if on_ac_power; then got=ac; else got=bat; fi
  if [ "$got" = "$2" ]; then echo "ok   $1"; else echo "FAIL $1: wanted $2 got $got"; fails=$((fails+1)); fi
  rm -rf "$tmp/ps"
}
mk BAT0 Battery BAT0/status=Discharging; mk ucsi-source-psy-USBC000:001 USB ucsi-source-psy-USBC000:001/online=1; mk ACAD Mains ACAD/online=0
case_ "unplugged, USB-C port says online: still battery" bat
mk BAT0 Battery BAT0/status=Charging; mk ACAD Mains ACAD/online=1
case_ "charging: AC" ac
mk BAT0 Battery BAT0/status=Full; mk ACAD Mains ACAD/online=1
case_ "full on the charger: AC" ac
mk BAT0 Battery BAT0/status="Not charging"; mk ACAD Mains ACAD/online=0; mk ucsi-x USB ucsi-x/online=1
case_ "not charging, Mains says 0, USB-C says 1: battery" bat
mk BAT0 Battery BAT0/status="Not charging"; mk ucsi-x USB ucsi-x/online=1
case_ "USB-C-only laptop, battery full, port online: AC" ac
mk mouse Battery mouse/status=Discharging mouse/scope=Device; mk ACAD Mains ACAD/online=1; mk BAT0 Battery BAT0/status=Full
case_ "a wireless mouse battery is ignored" ac
mk ACAD Mains ACAD/online=0
case_ "desktop (no battery): AC" ac
[ "$fails" -eq 0 ] && echo "ac-detect: all passed" || exit 1
