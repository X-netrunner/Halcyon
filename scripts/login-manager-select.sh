#!/usr/bin/env bash
# login-manager-select.sh : which login manager (display manager) starts at boot, among the ones installed on THIS machine.
#   login-manager-select.sh list        the installed ones, one per line (the active one is marked)
#   login-manager-select.sh json        {"dms":["sddm","greetd"],"active":"sddm"}  (the same detection Settings uses: startup-conf.sh)
#   login-manager-select.sh active      the one that starts at boot ("" = none: a text console)
#   login-manager-select.sh use NAME    make NAME the login manager for the next boot (asks for your sudo password once)
# Nothing is installed or removed: only the display-manager.service link changes (systemctl enable --force), the same thing
# halcyon-greeter.sh does for greetd. Ctrl+Alt+F2 is always a text login if a login screen ever fails.
CANDIDATES="sddm gdm gdm3 lightdm greetd ly lxdm cosmic-greeter plasma-login-manager"
UNIT_DIRS="/usr/lib/systemd/system /lib/systemd/system /etc/systemd/system"

installed() {
  local d dir
  for d in $CANDIDATES; do
    for dir in $UNIT_DIRS; do
      [ -e "$dir/$d.service" ] && { echo "$d"; break; }
    done
  done
}
active() {
  local a; a="$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service 2>/dev/null)"
  case "$a" in display-manager|"") a="" ;; esac
  echo "$a"
}

case "${1:-list}" in
  list)
    a="$(active)"; n=0
    for d in $(installed); do
      n=$((n + 1)); mark=""
      if [ "$d" = "$a" ]; then mark="   [active]"; fi
      echo "$d$mark"
    done
    if [ "$n" -eq 0 ]; then echo "No login manager is installed: you get a text console. Halcyon can still log you in, see Settings, Login screen."; fi
    ;;
  json)
    first=1; printf '{"dms":['
    for d in $(installed); do [ "$first" = 1 ] || printf ','; first=0; printf '"%s"' "$d"; done
    printf '],"active":"%s"}\n' "$(active)"
    ;;
  active) active ;;
  use)
    want="${2:-}"
    [ -n "$want" ] || { echo "usage: login-manager-select.sh use NAME  (login-manager-select.sh list shows the installed ones)" >&2; exit 2; }
    ok=0; for d in $(installed); do [ "$d" = "$want" ] && ok=1; done
    [ "$ok" = 1 ] || { echo "'$want' is not installed on this machine. Installed: $(installed | tr '\n' ' ')" >&2; exit 1; }
    if [ "$(active)" = "$want" ]; then echo "$want is already the login manager."; exit 0; fi
    echo "Login manager at the next boot: $(active | grep . || echo none)  ->  $want"
    command -v sudo >/dev/null 2>&1 || { echo "sudo is not installed: run  systemctl enable --force $want.service  as root." >&2; exit 1; }
    sudo systemctl enable --force "$want.service" || { echo "Could not enable $want.service." >&2; exit 1; }
    echo "Done. $want starts at the next boot (nothing changes until then)."
    ;;
  *) echo "usage: login-manager-select.sh list | json | active | use NAME" >&2; exit 2 ;;
esac
