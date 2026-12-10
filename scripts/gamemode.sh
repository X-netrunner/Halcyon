#!/usr/bin/env bash
# Gaming mode: on | off | toggle | status. Run by the island (Gaming chip / Settings / SUPER+F10).
#   on   performance power profile (Auto power paused), Hyprland animations / blur / shadows / gaps / rounding off,
#        allow tearing, VRR, direct scanout, CPU governor performance, GPU maximum performance, Caffeine on, DND on,
#        background helpers stopped, RAM cache trimmed & defragmented, background browser/electron apps deprioritized,
#        vendor cooling fan curves engaged to prevent thermal throttling,
#        Ollama's loaded models unloaded (so its GPU VRAM is given to the game),
#        the antivirus at low CPU / disk priority with its AI analyzer and ClamAV's updater paused (halcyon-tune).
#   off  power profile, CPU/GPU, Hyprland config restored; Caffeine and DND go back to what they were before (a Caffeine or
#        DND you had switched on yourself stays on); background apps priority restored.
#
# Edit ~/.config/Halcyon/gamemode.conf to customize behavior:
#   KILL="cava baloo_file baloo_file_extractor tracker-miner-fs-3 tracker-extract-3 syncthing dropbox nextcloud transmission-qt qbittorrent"
#   STOP_SERVICES="halcyon-updates.timer"
#   THROTTLE_APPS="firefox chrome chromium brave discord vesktop spotify slack code electron"
#   RECLAIM_RAM=yes
#   FAN_BOOST=yes

STATE="${HALCYON_GAMEMODE_STATE:-/dev/shm/halcyon-gamemode}"     # (the override is for tests/gamemode-power.test.sh)
CONF="$HOME/.config/Halcyon/gamemode.conf"
KILL="cava baloo_file baloo_file_extractor tracker-miner-fs-3 tracker-extract-3 syncthing dropbox nextcloud transmission-qt qbittorrent"
STOP_SERVICES="halcyon-updates.timer"
THROTTLE_APPS="firefox chrome chromium brave discord vesktop spotify slack code electron"
RECLAIM_RAM=yes
FAN_BOOST=yes
[ -f "$CONF" ] && . "$CONF"

note() { command -v notify-send >/dev/null && ( timeout 3 notify-send -a Halcyon -i applications-games -t 3500 "Gaming mode" "$1" >/dev/null 2>&1 & ); }
hl() { timeout 4 hyprctl "$@" >/dev/null 2>&1; }
island() { timeout 4 quickshell ipc -p "$HOME/.config/Halcyon/quickshell/island" call island "$@" >/dev/null 2>&1; }

# every model Ollama has in memory is let go (keep_alive 0), so its GPU memory is the game's. In the background: never slows `on`.
ollama_unload() {
  command -v curl >/dev/null && command -v jq >/dev/null || return 0
  local h="${OLLAMA_HOST:-127.0.0.1:11434}" m
  case "$h" in http://*|https://*) ;; *) h="http://$h" ;; esac
  timeout 3 curl -fsS "$h/api/ps" 2>/dev/null | jq -r '.models[]?.name // empty' 2>/dev/null | while IFS= read -r m; do
    timeout 10 curl -fsS "$h/api/generate" -d "$(jq -nc --arg m "$m" '{model: $m, keep_alive: 0}')" >/dev/null 2>&1
  done
}
dnd_was_on() { grep -q '"dnd": *true' "$HOME/.local/state/island/settings.json" 2>/dev/null; }

on() {
  # /dev/shm is writable by every local user: a symlink or a file owned by someone else is not our state, so refuse it
  if [ -L "$STATE" ] || { [ -e "$STATE" ] && [ ! -O "$STATE" ]; }; then
    note "Not started: $STATE is not yours (remove it as root)"; return 1
  fi
  [ -f "$STATE" ] && return 0     # already on

  # Save state
  prof=$(powerprofilesctl get 2>/dev/null || echo balanced)
  auto=no; systemctl --user is-active --quiet power-manager.service && auto=yes
  caf=no; [ "$(bash "$HOME/.config/Halcyon/scripts/caffeine.sh" status 2>/dev/null)" = on ] && caf=yes
  dnd=no; dnd_was_on && dnd=yes
  gmd=no; systemctl --user is-active --quiet gamemoded.service && gmd=yes

  # Multi-vendor platform/fan curve check (ASUS, HP, etc.)
  asus_prof=""
  if [ "${FAN_BOOST:-yes}" = yes ] && command -v asusctl >/dev/null 2>&1; then
    asus_prof=$(asusctl profile get 2>/dev/null | awk '/Active profile:/ {print $3}')
  fi

  # NVIDIA GPU PowerMizer query
  nvpm=""
  if command -v nvidia-settings >/dev/null 2>&1; then
    nvpm=$(timeout 4 nvidia-settings -t -q '[gpu:0]/GPUPowerMizerMode' 2>/dev/null | head -n1)
    case "$nvpm" in ''|*[!0-9]*) nvpm="" ;; esac
  fi

  # Reclaim CPU and RAM bandwidth from background apps (deprioritize them to low priority)
  throttled_pids=""
  if [ -n "$THROTTLE_APPS" ]; then
    for app in $THROTTLE_APPS; do
      for pid in $(pgrep -u "$UID" -x "$app" 2>/dev/null); do
        renice +15 -p "$pid" >/dev/null 2>&1 && throttled_pids+="$pid "
      done
    done
  fi

  # Check if laptop is running on AC or Battery
  # (the battery's own status first: a USB-C port can say online=1 with no charger behind it)
  ac_on=no
  bat_st=$(cat /sys/class/power_supply/BAT*/status 2>/dev/null | head -n1)
  case "$bat_st" in
    Charging) ac_on=yes ;;
    Discharging) ac_on=no ;;
    *) for f in /sys/class/power_supply/*/online; do
         case "$(cat "$(dirname "$f")/type" 2>/dev/null)" in Mains) [ "$(cat "$f" 2>/dev/null)" = 1 ] && ac_on=yes ;; esac
       done
       [ -z "$bat_st" ] && ac_on=yes ;;
  esac

  (umask 077; {
    echo "profile=$prof"
    echo "auto=$auto"
    echo "caf=$caf"
    echo "dnd=$dnd"
    echo "stopped=$(for s in $STOP_SERVICES; do systemctl --user is-active --quiet "$s" && printf '%s ' "$s"; done)"
    echo "nvpm=$nvpm"
    echo "gmd=$gmd"
    echo "asus_prof=$asus_prof"
    echo "throttled_pids=$throttled_pids"
  } > "$STATE")

  # 1. Power Manager & Power Profile -> Performance (Standard ACPI across all laptops: HP, ASUS, Lenovo, Dell)
  timeout 4 systemctl --user stop power-manager.service 2>/dev/null
  timeout 4 powerprofilesctl set performance 2>/dev/null

  # 2. Hardware Vendor Fan / Thermal Boost (e.g. ASUS Overboost to prevent thermal throttling)
  if [ -n "$asus_prof" ]; then
    asusctl profile set Performance >/dev/null 2>&1 || true
  fi

  # 3. CPU governor / EPP / turbo, GPU clocks, swappiness, Wi-Fi power save (root part: halcyon-tune)
  timeout 6 sudo -n /usr/local/bin/halcyon-tune game-on 2>/dev/null || tune_failed=1

  # 4. NVIDIA: prefer maximum performance
  [ -n "$nvpm" ] && timeout 4 nvidia-settings -a '[gpu:0]/GPUPowerMizerMode=1' >/dev/null 2>&1

  # 5. Feral GameMode daemon (per-game renice / ioprio / GPU hints)
  systemctl --user start gamemoded.service >/dev/null 2>&1

  # 6. Hyprland: effects off + low-latency direct scanout
  hl eval "hl.config({ animations = { enabled = false }, decoration = { blur = { enabled = false }, shadow = { enabled = false }, rounding = 0, dim_inactive = false }, general = { gaps_in = 0, gaps_out = 0 } })"
  hl eval "hl.config({ general = { allow_tearing = true } })"
  hl eval "hl.config({ misc = { vrr = 1 } })"
  hl eval "hl.config({ render = { direct_scanout = true } })"

  # 7. Caffeine (no sleep / dim) and Do not disturb (no popups)
  [ "$caf" = yes ] || bash "$HOME/.config/Halcyon/scripts/caffeine.sh" on 2>/dev/null || true
  island dndset true

  # 8. Reclaim RAM: cache trimming and buffer sync
  if [ "${RECLAIM_RAM:-yes}" = yes ]; then
    command -v hal >/dev/null 2>&1 && ( timeout 5 hal cache-trim --force >/dev/null 2>&1 & )
    sync
  fi

  # 9. Stop background services & kill process list
  for s in $STOP_SERVICES; do systemctl --user stop "$s" 2>/dev/null; done
  for p in $KILL; do pkill -x "$p" 2>/dev/null; done

  # 10. Ollama: free VRAM holding models
  ( ollama_unload & )

  if [ "$ac_on" = no ]; then
    note "On (Battery): High performance active. Plug in AC power for full hardware wattage."
  elif [ -n "$tune_failed" ]; then
    note "On (Visuals & scheduling): Run install.sh again for root CPU/GPU boost."
  else
    note "On: CPU/GPU at full speed, fans boosted, VRR allowed, RAM reclaimed from apps."
  fi
}

off() {
  [ -f "$STATE" ] || return 0
  # read the saved values; never `source` this file: /dev/shm is writable by every local user
  profile=balanced; auto=no; caf=no; dnd=no; stopped=""; nvpm=""; gmd=yes; asus_prof=""; throttled_pids=""
  while IFS='=' read -r k v; do
    case "$k" in
      profile) case "$v" in power-saver|balanced|performance) profile=$v ;; esac ;;
      auto) [ "$v" = yes ] && auto=yes ;;
      caf) [ "$v" = yes ] && caf=yes ;;
      dnd) [ "$v" = yes ] && dnd=yes ;;
      stopped) for u in $v; do [[ $u =~ ^[A-Za-z0-9@:._-]+$ ]] && stopped+="$u "; done ;;     # unit names only
      nvpm) case "$v" in [0-9]|[0-9][0-9]) nvpm=$v ;; esac ;;
      gmd) [ "$v" = no ] && gmd=no ;;
      asus_prof) asus_prof="$v" ;;
      throttled_pids) throttled_pids="$v" ;;
    esac
  done < "$STATE"
  rm -f "$STATE"

  # Hyprland first: restore animations / blur / gaps
  hl reload

  # Feral's gamemoded: stopped again if `on` started it
  [ "$gmd" = yes ] || systemctl --user stop gamemoded.service >/dev/null 2>&1

  # Power profile and manager: the user has the last word. Gaming mode put "performance" on ONCE; if that is still what is set (and
  # Auto is not running), the profile from before is put back. If the user picked something else while Gaming mode was on (Battery
  # saver, Balanced, or Auto), that choice is theirs and nothing here touches it.
  now_prof=$(powerprofilesctl get 2>/dev/null || echo "")
  mgr_now=no; systemctl --user is-active --quiet power-manager.service && mgr_now=yes
  if [ "$mgr_now" = no ] && { [ "$now_prof" = performance ] || [ -z "$now_prof" ]; }; then
    # Restore vendor fan/profile
    if [ -n "$asus_prof" ] && command -v asusctl >/dev/null 2>&1; then
      asusctl profile set "${asus_prof:-Balanced}" >/dev/null 2>&1 || true
    fi
    timeout 4 powerprofilesctl set "${profile:-balanced}" 2>/dev/null
    [ "$auto" = yes ] && timeout 4 systemctl --user start power-manager.service 2>/dev/null
  fi

  # Restore background app priority
  for pid in $throttled_pids; do
    renice 0 -p "$pid" >/dev/null 2>&1 || true
  done

  # Restore CPU / GPU / Wi-Fi settings
  timeout 6 sudo -n /usr/local/bin/halcyon-tune game-off 2>/dev/null
  [ -n "$nvpm" ] && timeout 4 nvidia-settings -a "[gpu:0]/GPUPowerMizerMode=$nvpm" >/dev/null 2>&1

  # Caffeine and DND: only switch off what Gaming mode switched on
  [ "$caf" = yes ] || bash "$HOME/.config/Halcyon/scripts/caffeine.sh" off 2>/dev/null || true
  [ "$dnd" = yes ] || island dndset false

  # Restore background services
  for s in $stopped; do systemctl --user start "$s" 2>/dev/null; done

  note "Off: System and background apps restored to normal mode."
}

case "${1:-toggle}" in
  on) on ;;
  off) off ;;
  status) [ -f "$STATE" ] && echo on || echo off ;;
  *) if [ -f "$STATE" ]; then off; else on; fi ;;
esac
