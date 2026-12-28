#!/usr/bin/env bash
# load-overlay.sh start login|reload | step "text" | done | fail
# The loading bar shown while the island starts. It is its own small Quickshell, so it keeps moving while the island is busy.
# Each load's length is saved (~/.cache/island/load-time-<kind>) and used to fill the bar next time; every load is also
# written to ~/.cache/island/load-times.log, so a slow one can be looked at.
RICE="${HALCYON_DIR:-$HOME/.config/Halcyon}"
run="${XDG_RUNTIME_DIR:-/tmp}/halcyon-load"
cache="$HOME/.cache/island"
mkdir -p "$cache"
now() { date +%s%3N; }
case "${1:-}" in
  start)
    kind="${2:-reload}"; case "$kind" in login|reload) ;; *) kind=reload ;; esac
    qs="$(command -v quickshell || command -v qs)" || exit 0
    exp="$(cat "$cache/load-time-$kind" 2>/dev/null)"; [[ "$exp" =~ ^[0-9]+$ ]] || exp=0
    text="Starting Halcyon"; [ "$kind" = reload ] && text="Reloading Hyprland"
    printf '%s\n%s\n%s\n%s\n' "$kind" "$(now)" "$exp" "$text" > "$run"
    pkill -f -- "-p $RICE/quickshell/splash" 2>/dev/null
    QSG_RHI_BACKEND=opengl QSG_RENDER_LOOP=basic setsid -f "$qs" -p "$RICE/quickshell/splash" >/dev/null 2>&1
    ;;
  step)
    [ -f "$run" ] || exit 0
    { head -n 3 "$run"; printf '%s\n' "${2:-Loading}"; } > "$run.tmp" && mv -f "$run.tmp" "$run"
    ;;
  fail)                               # the load did not work: say so for a moment, close, keep the time out of the history
    [ -f "$run" ] || exit 0
    "$0" step "Reload failed"
    sleep 1.5
    rm -f "$run"
    ;;
  done)
    [ -f "$run" ] || exit 0
    { read -r kind; read -r t0; } < "$run"
    took=$(( $(now) - t0 ))
    rm -f "$run"                      # the overlay sees the file is gone, fills the bar and quits
    [ "$took" -lt 120000 ] || exit 0
    printf '%s\n' "$took" > "$cache/load-time-$kind"
    printf '%s  %s  %s.%01d s\n' "$(date '+%F %T')" "$kind" $((took / 1000)) $((took % 1000 / 100)) >> "$cache/load-times.log"
    ;;
esac
exit 0
