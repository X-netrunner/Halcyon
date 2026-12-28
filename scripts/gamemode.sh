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

# Is a charger in? (the battery's own status first: a USB-C port can say online=1 with no charger behind it)
PS="${HALCYON_POWER_SUPPLY:-/sys/class/power_supply}"
PICK="$HOME/.local/state/island/power-pick"
on_ac() {
  local st f
  st=$(cat "$PS"/BAT*/status 2>/dev/null | head -n1)
  case "$st" in
    Charging) return 0 ;;
    Discharging) return 1 ;;
  esac
  for f in "$PS"/*/online; do
    [ "$(cat "${f%/online}/type" 2>/dev/null)" = Mains ] && [ "$(cat "$f" 2>/dev/null)" = 1 ] && return 0
  done
  [ -z "$st" ]     # no battery at all: a desktop
}

# did the user pick Performance by hand (island) at or after time $1?
picked_perf_since() {
  local p t
  read -r p t < "$PICK" 2>/dev/null || return 1
  [ "$p" = performance ] && [ "${t:-0}" -ge "$1" ] 2>/dev/null
}

# CPU / fan / GPU at full speed. Only on the charger, or when the user chose Performance himself.
boost() {
  timeout 4 powerprofilesctl set performance 2>/dev/null
  [ -n "$1" ] && asusctl profile set Performance >/dev/null 2>&1
  timeout 6 sudo -n /usr/local/bin/halcyon-tune game-on 2>/dev/null || return 1
  [ -n "$2" ] && timeout 4 nvidia-settings -a '[gpu:0]/GPUPowerMizerMode=1' >/dev/null 2>&1
  return 0
}

# hand the hardware back and stop at Balanced. halcyon-tune first: it restores what it saved, which may say performance.
cap() {
  timeout 6 sudo -n /usr/local/bin/halcyon-tune game-off 2>/dev/null
  [ -n "$2" ] && timeout 4 nvidia-settings -a "[gpu:0]/GPUPowerMizerMode=$2" >/dev/null 2>&1
  [ -n "$1" ] && asusctl profile set Balanced >/dev/null 2>&1
  timeout 4 powerprofilesctl set balanced 2>/dev/null
}

# runs beside Gaming mode: the charger going out drops to Balanced, coming back restores full speed
watch_power() {   # watch_power SINCE WAS_AC ASUS NVPM
  local since=$1 was=$2 now
  while sleep "${HALCYON_GAMEMODE_POLL:-5}"; do
    grep -qx "since=$since" "$STATE" 2>/dev/null || return 0     # Gaming mode ended (or restarted)
    now=no; on_ac && now=yes
    [ "$now" = "$was" ] && continue
    was=$now
    systemctl --user is-active --quiet power-manager.service && continue       # Auto is in charge
    if [ "$now" = no ]; then
      picked_perf_since "$since" && continue                                   # his own choice stays
      [ "$(powerprofilesctl get 2>/dev/null)" = performance ] && cap "$3" "$4"
    else
      # only from Balanced (what cap set): a Battery saver picked meanwhile stays
      [ "$(powerprofilesctl get 2>/dev/null)" = balanced ] && ! picked_lower_since "$since" && boost "$3" "$4"
    fi
  done
}
picked_lower_since() {
  local p t
  read -r p t < "$PICK" 2>/dev/null || return 1
  [ "$p" != performance ] && [ "${t:-0}" -ge "$1" ] 2>/dev/null
}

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

  ac_on=no; on_ac && ac_on=yes
  # on battery, Performance is used only if the user had already chosen it himself (Auto's own pick does not count)
  full=$ac_on
  [ "$auto" = no ] && [ "$prof" = performance ] && full=yes
  since=$(date +%s)

  (umask 077; {
    echo "profile=$prof"
    echo "since=$since"
    echo "auto=$auto"
    echo "caf=$caf"
    echo "dnd=$dnd"
    echo "stopped=$(for s in $STOP_SERVICES; do systemctl --user is-active --quiet "$s" && printf '%s ' "$s"; done)"
    echo "nvpm=$nvpm"
    echo "gmd=$gmd"
    echo "asus_prof=$asus_prof"
    echo "throttled_pids=$throttled_pids"
  } > "$STATE")

  # 1-4. Power profile, vendor fan, CPU governor / GPU clocks / Wi-Fi power save (halcyon-tune), NVIDIA.
  timeout 4 systemctl --user stop power-manager.service 2>/dev/null
  if [ "$full" = yes ]; then
    boost "$asus_prof" "$nvpm" || tune_failed=1
  else
    cap "$asus_prof" "$nvpm"
  fi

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

  ( watch_power "$since" "$ac_on" "$asus_prof" "$nvpm" ) >/dev/null 2>&1 </dev/null &
  disown 2>/dev/null

  if [ "$full" = no ]; then
    note "On (battery): staying on Balanced. Pick Performance yourself if you want full speed."
  elif [ -n "$tune_failed" ]; then
    note "On (Visuals & scheduling): Run install.sh again for root CPU/GPU boost."
  else
    note "On: CPU/GPU at full speed, fans boosted, VRR allowed, RAM reclaimed from apps."
  fi
}

off() {
  [ -f "$STATE" ] || return 0
  # read the saved values; never `source` this file: /dev/shm is writable by every local user
  profile=balanced; auto=no; caf=no; dnd=no; stopped=""; nvpm=""; gmd=yes; asus_prof=""; throttled_pids=""; since=0
  while IFS='=' read -r k v; do
    case "$k" in
      profile) case "$v" in power-saver|balanced|performance) profile=$v ;; esac ;;
      auto) [ "$v" = yes ] && auto=yes ;;
      since) [[ $v =~ ^[0-9]+$ ]] && since=$v ;;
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
  timeout 6 sudo -n /usr/local/bin/halcyon-tune game-off 2>/dev/null
  mgr_now=no; systemctl --user is-active --quiet power-manager.service && mgr_now=yes
  if ! on_ac && [ "$profile" = performance ] && { [ "$auto" = yes ] || ! picked_perf_since 0; }; then profile=balanced; fi
  capped=no     # Balanced because Gaming mode was on battery, not because the user picked it
  [ "$now_prof" = balanced ] && ! on_ac && ! picked_lower_since "$since" && capped=yes
  if [ "$mgr_now" = no ] && { [ "$now_prof" = performance ] || [ -z "$now_prof" ] || [ "$capped" = yes ]; }; then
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
