#!/usr/bin/env bash
# rice-switch.sh : move from Halcyon to another rice, and back, in one step.
#
#   rice-switch.sh list                what you can switch to (and which one is active)
#   rice-switch.sh json                the same as one line of JSON (Settings > System > Switch rice reads it)
#   rice-switch.sh use ID [--yes] [--no-logout]   switch to that rice, then log out so you can start it (--no-logout: stay logged in)
#   rice-switch.sh back [--yes] [--no-logout]   switch back to Halcyon (this is also what the command  use-halcyon  runs)
#   rice-switch.sh find [DIR]          search your folders (or DIR) for Hyprland configs, pick one from a list, name it, done
#   rice-switch.sh folder              open the folder your rices live in (~/.config/hypr-rices) in the file manager: drop a rice folder there
#   rice-switch.sh scan [DIR...]       just list what  find  would offer (path, suggested name), one per line
#   (RICE_QUIET=1 in the environment: no dialog windows, every message goes to stdout. Settings' own "Add a rice" window uses it.)
#   rice-switch.sh add [NAME] [FILE|DIR]   keep a Hyprland config as a rice of your own. A folder (say a cloned dotfiles repo) is
#                                      searched for its config; with nothing given it runs  find
#   rice-switch.sh install NAME FILE   run a rice's install.sh (in a terminal, YOU answer its questions) and record everything it changes
#   rice-switch.sh remove NAME         delete a rice completely: undo what its installer changed (files, folders, enabled user services),
#                                      delete its saved copy, and list the packages / system files it added (see below)
#   rice-switch.sh active              the id of the active rice: halcyon, or the one you switched to
#
# How it works. Halcyon's installer made ~/.config/hypr/hyprland.lua a two-line stub that loads Halcyon, and put what was there
# before into ~/.config/hypr/backup-<date>/. While another rice is active the login-screen session called "Halcyon" starts that rice
# too (launch/halcyon.sh reads rice-active); use-halcyon / back makes it start Halcyon again. The plain "Hyprland" session, and a text console start, run whatever
# ~/.config/hypr/hyprland.* says. Switching a rice is just changing what that file is:
#   use ID    puts the rice's config where Hyprland looks for it (Halcyon's stub is not kept: it is two lines, `back` writes it again;
#             any other config that was there is backed up first, nothing is ever deleted)
#   back      puts the Halcyon stub back (the rice's own file is backed up first, so it is still listed)
# Then log in again: pick "Hyprland" on the login screen for the rice or "Halcyon" for Halcyon (a text-console / auto-login start
# follows the choice by itself: launch/halcyon-login.sh reads it). Other desktops (Plasma, GNOME, sway ...) are listed too: they
# need no file change, so "switching" to one only logs you out and tells you which session to pick.
#
# Where the rices come from:  ~/.config/hypr/backup-*/ (your configs from before Halcyon), ~/.config/hypr-rices/NAME/
# (rices you added with  add ), and the other Wayland sessions installed on the machine.
#
# A rice that came from an install.sh. The installer may write all over your home folder (hypr modules, a Quickshell config, bar,
# themes, fonts, scripts, shell rc lines, user services ...). Before it runs, this script takes a list of those places (and a copy of
# the small files in them); afterwards it compares. What was created or changed is kept in ~/.config/hypr-rices/NAME/.halcyon-rice/
# (overlay/ = the rice as the installer left it). Then:
#   use / back   (another rice, or Halcyon) first UNDOES the applied rice: files it created are removed, files it changed get their
#                old content back (anything you edited since is captured into overlay/ first, so  use  brings it back again)
#   use NAME     puts the overlay back (what it replaces is backed up first)
#   remove NAME  undoes it if applied, then deletes the saved copy, and lists the pacman packages that appeared in the pacman log
#                while the installer ran (removed only if you confirm, with pacman asking its own questions) and system files
#                (/etc, /usr/local ...) that changed: those need root, so they are listed, never touched.
# The installer is NEVER given --yes / --noconfirm / extra flags by this script: you read what it is, answer yes once to run it, and
# every question it asks reaches you.
# Only this script's own files are touched: ~/.config/hypr/hyprland.lua|.conf, ~/.config/hypr-rices, ~/.local/state/island/rice-active
# and ~/.local/bin/use-halcyon.
set -u

RICE="${HALCYON_DIR:-$HOME/.config/Halcyon}"
HYPR="${HALCYON_HYPR_DIR:-$HOME/.config/hypr}"
STORE="${HALCYON_RICES:-$HOME/.config/hypr-rices}"
STATE="${HALCYON_STATE_DIR:-$HOME/.local/state/island}"
ACTIVE_F="$STATE/rice-active"
PLACED_F="$STATE/rice-placed"
APPLIED_D="$STATE/rice-applied"          # exists while an installed rice is applied: name, created, replaced, pre/
META=".halcyon-rice"                      # inside a rice folder: overlay/, packages, system, size (never copied into ~/.config/hypr)
STAMP="$(date +%Y%m%d-%H%M%S)"
STUB='-- Halcyon: loads the whole rice from ~/.config/Halcyon (written by install.sh)
dofile(os.getenv("HOME") .. "/.config/Halcyon/hyprland.lua")'

say()  { printf '%s\n' "$*"; }
warn() { printf '%s\n' "$*" >&2; }
die()  { warn "rice-switch: $*"; exit 1; }
notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a Halcyon -i preferences-desktop-theme "Switch rice" "$1" 2>/dev/null; return 0; }

is_stub() { [ -f "$1" ] && grep -q "Halcyon/hyprland.lua" "$1" 2>/dev/null; }
sum_of()  { cksum < "$1" 2>/dev/null | cut -d' ' -f1; }
safe_id() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }
entry_of() {      # the config file of a folder: Hyprland prefers hyprland.lua over hyprland.conf
  [ -f "$1/hyprland.lua" ] && { echo "$1/hyprland.lua"; return 0; }
  [ -f "$1/hyprland.conf" ] && { echo "$1/hyprland.conf"; return 0; }
  return 1
}
active() { local a; a="$(head -n1 "$ACTIVE_F" 2>/dev/null)"; case "$a" in ""|halcyon) echo halcyon ;; *) echo "$a" ;; esac; }
json_str() { local s=${1//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\t'/ }; printf '%s' "$s"; }

# ------------------------------------------------------------------------------------------------ what can be switched to
# one rice per line:  id <TAB> kind (config | session) <TAB> name <TAB> file (config) or session id (session)
rices() {
  local d e id stamp pretty sum seen=" " f
  # 1. the configs Halcyon's installer moved aside
  for d in "$HYPR"/backup-*/; do
    [ -d "$d" ] || continue
    d="${d%/}"; e="$(entry_of "$d")" || continue
    is_stub "$e" && continue
    sum="$(sum_of "$e")"; case "$seen" in *" $sum "*) continue ;; esac; seen="$seen$sum "
    stamp="${d##*/backup-}"; id="$(safe_id "backup-$stamp")"
    pretty="$(printf '%s' "$stamp" | sed -n 's/^\([0-9]\{4\}\)\([0-9]\{2\}\)\([0-9]\{2\}\).*/\1-\2-\3/p')"
    printf '%s\tconfig\t%s\t%s\n' "$id" "Your earlier Hyprland config${pretty:+ ($pretty)}" "$e"
  done
  # 2. the rices you added yourself
  for d in "$STORE"/*/; do
    [ -d "$d" ] || continue
    d="${d%/}"; e="$(entry_of "$d")" || continue
    printf '%s\tconfig\t%s\t%s\n' "$(safe_id "own-${d##*/}")" "${d##*/}" "$e"
  done
  # 3. other desktops that have a login-screen session (Halcyon itself and plain Hyprland, which is "the active rice", are left out)
  if [ -f "$RICE/greeter/sessions.sh" ]; then
    sh "$RICE/greeter/sessions.sh" 2>/dev/null | while IFS=$'\t' read -r n x _ sid; do
      [ -n "$sid" ] || continue
      case "$sid" in halcyon|hyprland|hyprland-uwsm) continue ;; esac
      case "$x" in *start-halcyon*|*halcyon.sh*) continue ;; esac
      printf 'session-%s\tsession\t%s\t%s\n' "$(safe_id "$sid")" "$n" "$sid"
    done
  fi
}
find_rice() { rices | awk -F'\t' -v id="$1" '$1==id{print; exit}'; }

cmd_list() {
  local a; a="$(active)"
  say "Active: $([ "$a" = halcyon ] && echo Halcyon || echo "$a")"
  local n=0 id kind name _
  while IFS=$'\t' read -r id kind name _; do
    [ -n "$id" ] || continue; n=$((n + 1))
    printf '  %-28s %-8s %s%s\n' "$id" "$kind" "$name" "$([ "$id" = "$a" ] && echo '   <- active')"
  done < <(rices)
  [ "$n" -gt 0 ] || say "  (no other rice found. Keep one with:  rice-switch.sh add NAME /path/to/hyprland.conf)"
  return 0
}

cmd_json() {
  local first=1 id kind name _
  printf '['
  while IFS=$'\t' read -r id kind name _; do
    [ -n "$id" ] || continue
    [ "$first" = 1 ] || printf ','; first=0
    printf '{"id":"%s","kind":"%s","name":"%s"}' "$(json_str "$id")" "$kind" "$(json_str "$name")"
  done < <(rices)
  printf ']\n'
}

# ------------------------------------------------------------------------------------------------ doing it
confirm() {   # confirm "question"  : Enter / y = yes. --yes skips it. No terminal and no --yes = no.
  [ "${YES:-0}" = 1 ] && return 0
  [ -t 0 ] || return 1
  local r; read -r -p "$1 [Y/n] " r; case "$r" in ""|y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

saved_already() {   # saved_already FILE-NAME CHECKSUM : is a copy with this content in a backup folder or in ~/.config/hypr-rices?
  local c
  for c in "$HYPR"/backup-*/"$1" "$STORE"/*/"$1"; do
    [ -f "$c" ] && [ "$(sum_of "$c")" = "$2" ] && return 0
  done
  return 1
}
stash_current() {   # move the config in ~/.config/hypr aside (unless it is Halcyon's stub, or a copy of it is saved already)
  local f cur="" target="${1:-}" tsum="" dir="$HYPR/backup-$STAMP"
  [ -n "$target" ] && tsum="$(sum_of "$target")"
  mkdir -p "$HYPR"
  for f in hyprland.lua hyprland.conf; do
    [ -e "$HYPR/$f" ] || continue
    if is_stub "$HYPR/$f"; then rm -f "$HYPR/$f"; continue; fi
    cur="$(sum_of "$HYPR/$f")"
    if [ -n "$tsum" ] && [ "$cur" = "$tsum" ]; then rm -f "$HYPR/$f"; continue; fi     # it IS the rice we are about to put back
    if saved_already "$f" "$cur"; then rm -f "$HYPR/$f"; continue; fi                  # an identical copy is kept in a backup folder / your rices
    mkdir -p "$dir" && mv "$HYPR/$f" "$dir/$f" && say "  kept your current $f in $dir"
  done
  # clean up sibling files/folders placed by the previous rice (back up if modified)
  if [ -f "$PLACED_F" ]; then
    local base kept=0 c
    while IFS= read -r base; do
      [ -n "$base" ] || continue
      case "$base" in backup-*|halcyon.conf|hyprland.lua|hyprland.conf|*/*) continue ;; esac
      [ -e "$HYPR/$base" ] || continue
      kept=0
      for c in "$STORE"/*/"$base"; do
        [ -e "$c" ] && diff -rq "$c" "$HYPR/$base" >/dev/null 2>&1 && { kept=1; break; }
      done
      if [ "$kept" = 1 ]; then rm -rf -- "${HYPR:?}/$base"
      else mkdir -p "$dir" && mv "$HYPR/$base" "$dir/$base" && say "  kept your current $base in $dir"; fi
    done < "$PLACED_F"
    rm -f "$PLACED_F"
  fi
}

make_use_halcyon() {   # the way back from the other rice, on PATH
  local bin="$HOME/.local/bin/use-halcyon"
  mkdir -p "$HOME/.local/bin" 2>/dev/null || return 0
  printf '#!/bin/sh\n# Written by Halcyon (scripts/rice-switch.sh): switch back to Halcyon and log out.\nexec bash "%s/scripts/rice-switch.sh" back "$@"\n' "$RICE" > "$bin" && chmod 755 "$bin"
}

end_session() {   # log out of the session we are running in (Hyprland of any config, then any logind session)
  if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl >/dev/null 2>&1; then
    local out; out="$(hyprctl dispatch 'hl.dsp.exit()' 2>&1)"
    [ "$out" = ok ] || hyprctl dispatch exit >/dev/null 2>&1 || true
    return 0
  fi
  [ -n "${XDG_SESSION_ID:-}" ] && command -v loginctl >/dev/null 2>&1 && loginctl terminate-session "$XDG_SESSION_ID" 2>/dev/null
  return 0
}

after_switch() {   # what to say, and the log out
  local what="$1" how="$2"
  say ""
  say "$what"
  say "$how"
  notify "$what $how"
  if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ "${NOLOGOUT:-0}" != 1 ]; then
    if confirm "Log out now? (save your work first)"; then say "Logging out ..."; sleep 1; end_session
    else say "Not logging out. Log out yourself when you are ready; the choice is already saved."; fi
  fi
}

restore_rice_siblings() {   # the rice's modules/ conf folders ... back beside its entry file; what they replace is backed up first
  local d="$1" it base dir="$HYPR/backup-$STAMP" placed=""
  case "$d" in "$STORE"/*) ;; *) return 0 ;; esac
  for it in "$d"/* "$d"/.[!.]*; do
    [ -e "$it" ] || continue
    base="$(basename "$it")"
    case "$base" in hyprland.lua|hyprland.conf|"$META") continue ;; esac
    if [ -e "$HYPR/$base" ] && ! diff -rq "$it" "$HYPR/$base" >/dev/null 2>&1; then
      mkdir -p "$dir" && mv "$HYPR/$base" "$dir/$base" && say "  kept your current $base in $dir"
    fi
    [ -e "$HYPR/$base" ] || cp -a "$it" "$HYPR/$base"
    placed="${placed}${base}"$'\n'
  done
  mkdir -p "$STATE" && printf '%s' "$placed" > "$PLACED_F"
}

cmd_use() {
  local id="${1:-}" line kind name src
  [ -n "$id" ] || die "usage: rice-switch.sh use ID   (rice-switch.sh list shows the ids)"
  if [ "$id" = halcyon ]; then cmd_back; return; fi
  line="$(find_rice "$id")"; [ -n "$line" ] || die "no rice called '$id' (rice-switch.sh list shows what there is)"
  IFS=$'\t' read -r _ kind name src <<<"$line"
  if [ "$kind" = session ]; then
    say "Switch to $name (a separate desktop)."
    confirm "Log out so you can pick it on the login screen?" || { say "Cancelled."; return 0; }
    after_switch "Ready for $name." "On the login screen, pick \"$name\" with the desktop chip bottom left (or Tab), then log in."
    return 0
  fi
  [ -f "$src" ] || die "its config is gone: $src"
  say "Switch to: $name"
  say "  config: $src"
  say "  Halcyon is not touched: the \"Halcyon\" login session always starts Halcyon, and  use-halcyon  switches ~/.config/hypr back."
  confirm "Go ahead?" || { say "Cancelled."; return 0; }
  unapply_current                       # an installed rice that is applied now: everything it changed is undone first
  stash_current "$src"
  if [ -d "$(dirname "$src")/$META" ]; then
    apply_overlay "${id#own-}"          # a rice that came from an install.sh: its whole overlay goes back
  else
    cp -p "$src" "$HYPR/$(basename "$src")" || die "could not copy $src into $HYPR"
    restore_rice_siblings "$(dirname "$src")"
  fi
  mkdir -p "$STATE" && printf '%s\n' "$id" > "$ACTIVE_F"
  make_use_halcyon
  after_switch "Switched to $name." "Log in again and pick \"Hyprland\" or \"Hyprland (uwsm-managed)\" on the login screen. \"Halcyon\" always starts Halcyon; run  use-halcyon  to switch ~/.config/hypr back."
}

cmd_back() {
  local a; a="$(active)"
  if [ "$a" = halcyon ] && is_stub "$HYPR/hyprland.lua"; then say "Halcyon is already the active rice."; return 0; fi
  say "Switch back to Halcyon."
  confirm "Go ahead?" || { say "Cancelled."; return 0; }
  unapply_current                       # everything the installed rice changed is undone (files removed / old content restored)
  stash_current ""
  mkdir -p "$HYPR" && printf '%s\n' "$STUB" > "$HYPR/hyprland.lua" || die "could not write $HYPR/hyprland.lua"
  rm -f "$ACTIVE_F"
  # the session we are in may be the other rice (use-halcyon) or Halcyon itself: log out either way
  after_switch "Halcyon is the active rice again." "Log in again and pick \"Halcyon\" (or \"Hyprland\") on the login screen. The other rice stays in the list; Delete there removes it for good."
}

# ------------------------------------------------------------------------------------------------ finding a rice to add
have_tty() { [ -t 0 ] && [ -t 1 ]; }
gui_kind() { command -v zenity >/dev/null 2>&1 && { echo zenity; return; }; command -v kdialog >/dev/null 2>&1 && { echo kdialog; return; }; command -v yad >/dev/null 2>&1 && { echo yad; return; }; return 1; }
tell() { if have_tty || [ "${RICE_QUIET:-0}" = 1 ]; then say "$*"; else notify "$*"; case "$(gui_kind)" in zenity) zenity --info --no-markup --title="Switch rice" --text="$*" --width=420 2>/dev/null ;; kdialog) kdialog --msgbox "$*" 2>/dev/null ;; esac; fi; return 0; }
short() { case "$1" in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }

# the names that say nothing: a rice is named after the folder it lives in, not after "hypr" or ".config"
suggest_name() {
  local d n; d="$(dirname "$1")"
  while [ "$d" != / ] && [ "$d" != "$HOME" ] && [ "$d" != . ]; do
    n="$(basename "$d")"
    case "$(printf '%s' "$n" | tr 'A-Z' 'a-z')" in
      hypr|hyprland|.config|config|conf|home|src|git|.local|share|etc|root|downloads|documents|support) d="$(dirname "$d")" ;;
      *) printf '%s' "$n" | sed 's/^\.*//'; return 0 ;;
    esac
  done
  printf 'rice'
}

known_sums() {   # checksums of the configs that are already offered (backups, your rices), so  find  does not list them again
  local f
  for f in "$HYPR"/backup-*/hyprland.lua "$HYPR"/backup-*/hyprland.conf "$STORE"/*/hyprland.lua "$STORE"/*/hyprland.conf; do
    [ -f "$f" ] && sum_of "$f"
  done
}

# scan [DIR...] : path <TAB> suggested name <TAB> short path, one per config found. Default: your whole home folder.
scan() {
  local roots=("$@") f sum seen=" $(known_sums | tr '\n' ' ') " dir
  [ ${#roots[@]} -gt 0 ] || roots=("$HOME")
  local skip=( -name .git -o -name node_modules -o -name .cache -o -name .steam -o -name .var -o -name .cargo -o -name .rustup -o -name .npm
               -o -name .mozilla -o -name '.wine*' -o -name snap -o -name .Trash -o -name Trash -o -name __pycache__
               -o -path "$RICE" -o -path "$STORE" -o -path "$HYPR/backup-*" )
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    is_stub "$f" && continue
    dir="$(dirname "$f")"
    case "$f" in */hyprland.conf) [ -f "$dir/hyprland.lua" ] && continue ;; esac     # Hyprland prefers the .lua next to it
    sum="$(sum_of "$f")"; case "$seen" in *" $sum "*) continue ;; esac; seen="$seen$sum "
    printf '%s\t%s\t%s\n' "$f" "$(suggest_name "$f")" "$(short "$f")"
  done < <(timeout 30 find "${roots[@]}" -xdev -maxdepth 7 \( "${skip[@]}" \) -prune -o -type f \( -name hyprland.conf -o -name hyprland.lua \) -print 2>/dev/null | sort)
  # a downloaded rice with an install.sh (in the rices folder, or a folder in Downloads that holds a Hyprland config)
  local d nm
  for d in "$STORE"/*/ "$HOME/Downloads"/*/; do
    d="${d%/}"; [ -f "$d/install.sh" ] && [ ! -d "$d/$META" ] || continue
    case "$d" in "$HOME/Downloads"/*) find "$d" -maxdepth 4 \( -name hyprland.lua -o -name hyprland.conf \) -print -quit 2>/dev/null | grep -q . || continue ;; esac
    nm="$(basename "$d" | sed 's/-main$//; s/-master$//')"
    printf '%s\t%s\t%s\n' "$d/install.sh" "$nm (runs its install.sh)" "$(short "$d/install.sh")"
  done
}
cmd_scan() { scan "$@"; }

# choose one of the lines of  scan  (path<TAB>name<TAB>short). Prints the path, or  ::browse  /  ::folder  for the extra rows.
choose_candidate() {
  local lines="$1" n=0 path name sh
  local -a rows=()
  while IFS=$'\t' read -r path name sh; do [ -n "$path" ] && { rows+=("$name" "$sh" "$path"); n=$((n + 1)); }; done <<<"$lines"
  case "$(gui_kind)" in
    zenity)
      zenity --list --title="Add a rice" --text="Found $n Hyprland config(s). Pick the one to add:" --width=760 --height=460 \
        --column=Name --column=Where --column=Path --hide-column=3 --print-column=3 \
        "${rows[@]}" 2>/dev/null
      return ;;
    kdialog)
      local -a m=(); local i
      for ((i = 0; i < ${#rows[@]}; i += 3)); do m+=("${rows[i+2]}" "${rows[i]}  -  ${rows[i+1]}"); done
      kdialog --menu "Found $n Hyprland config(s). Pick the one to add:" "${m[@]}" 2>/dev/null
      return ;;
  esac
  # no dialog tool: a terminal list (fzf when there is one)
  local i k=0 pick
  if command -v fzf >/dev/null 2>&1 && have_tty; then
    pick="$({ [ -n "$lines" ] && printf '%s\n' "$lines"; } | fzf --delimiter=$'\t' --with-nth=2,3 --prompt='rice> ' --height=40% --reverse | cut -f1)"
    printf '%s\n' "$pick"; return
  fi
  for ((i = 0; i < ${#rows[@]}; i += 3)); do k=$((k + 1)); printf '  %2d) %-24s %s\n' "$k" "${rows[i]}" "${rows[i+1]}" >&2; done
  printf '   p) type a path (a file or a folder)    q) cancel\n' >&2
  read -r -p "Which one? " pick
  case "$pick" in
    q|"") return 1 ;;
    p) printf '::path\n' ;;
    *[!0-9]*) return 1 ;;
    *) [ "$pick" -ge 1 ] && [ "$pick" -le "$k" ] && printf '%s\n' "${rows[(pick-1)*3+2]}" ;;
  esac
}

ask_name() {   # ask_name DEFAULT : prints the name
  local def="$1" r
  case "$(gui_kind)" in
    zenity) r="$(zenity --entry --title="Name this rice" --text="What should it be called?" --entry-text="$def" 2>/dev/null)" || return 1 ;;
    kdialog) r="$(kdialog --title "Name this rice" --inputbox "What should it be called?" "$def" 2>/dev/null)" || return 1 ;;
    *) if have_tty; then read -r -e -i "$def" -p "Name for this rice: " r || return 1; else r="$def"; fi ;;
  esac
  printf '%s\n' "${r:-$def}"
}

# add_from PATH [NAME] : PATH is a config file, or a folder that is searched for one
add_from() {
  local p="$1" name="${2:-}" found n
  if [ -d "$p" ]; then
    found="$(scan "$p")"
    n=$(printf '%s' "$found" | grep -c .)
    if [ "$n" -eq 0 ]; then tell "No hyprland.conf or hyprland.lua found in $(short "$p") (searched 7 folders deep)."; return 1; fi
    if [ "$n" -eq 1 ]; then p="$(printf '%s' "$found" | cut -f1)"
    else p="$(choose_candidate "$found")"; [ -n "$p" ] || return 1; case "$p" in ::*) tell "Pick one of the files in the list."; return 1 ;; esac; fi
  fi
  [ -f "$p" ] || { tell "That is not a file: $p"; return 1; }
  is_stub "$p" && { tell "That one is Halcyon's own stub, not another rice."; return 1; }
  [ -n "$name" ] || name="$(ask_name "$(suggest_name "$p")")" || { say "Cancelled."; return 1; }
  cmd_add_file "$name" "$p"
}

cmd_find() {   # find [DIR] : search, choose, name, add
  local roots=("$@") lines pick
  if [ ${#roots[@]} -eq 0 ]; then roots=("$HOME"); fi
  have_tty && say "Searching ${roots[*]} for hyprland.conf / hyprland.lua (a few seconds) ..." || notify "Searching for Hyprland configs…"
  lines="$(scan "${roots[@]}")"
  while :; do
    pick="$(choose_candidate "$lines")" || { say "Cancelled."; return 0; }
    case "$pick" in
      "") say "Cancelled."; return 0 ;;
      ::path) read -r -p "Path of the config file or folder: " pick; pick="${pick/#\~/$HOME}"; [ -n "$pick" ] || continue ;;
    esac
    add_from "$pick" && return 0
    return 1
  done
}

cmd_open() {   # open find|browse : from Settings. Dialogs when there is a dialog tool, else the same thing in a terminal.
  local c="${1:-find}"
  case "$c" in find) ;; *) die "open: find" ;; esac
  if gui_kind >/dev/null; then bash "$0" "$c"
  else bash "$RICE/scripts/apps.sh" term-exec bash -c 'bash "$1" "$2"; echo; read -n1 -r -p "Press any key to close "' x "$0" "$c"
  fi
}

cmd_folder() {   # the place rices live in, in the file manager: a rice folder dropped there shows up in Switch rice
  mkdir -p "$STORE"
  bash "$RICE/scripts/apps.sh" run files "$STORE" >/dev/null 2>&1 || setsid -f xdg-open "$STORE" >/dev/null 2>&1
  say "$STORE"
}

# A rice is usually more than its entry file: hyprland.lua does require("modules.x") and hyprland.conf sources ./conf/*.conf, which
# must sit next to it in ~/.config/hypr. So the files and folders beside the entry are kept with it (not for $HOME, Downloads and
# other catch-all folders, not .git, not above 50 MB), and  use  puts them back next to the entry.
copy_rice_siblings() {   # copy_rice_siblings SRC_DIR DST_DIR
  local src="$1" dst="$2" kb
  case "$src" in "$HOME"|"$HOME/"|/|"$HOME/Downloads"|"$HOME/Documents"|"$HOME/Desktop"|"$HOME/.config") say "Only the entry file is kept (its folder, $(short "$src"), is too general to copy)."; return 0 ;; esac
  kb="$(du -sk --exclude=.git "$src" 2>/dev/null | cut -f1)"; kb="${kb:-0}"
  if [ "$kb" -gt 51200 ]; then say "Only the entry file is kept ($(short "$src") is over 50 MB)."; return 0; fi
  tar -C "$src" --exclude=.git --exclude="$META" -cf - . 2>/dev/null | tar -C "$dst" -xf - 2>/dev/null
  say "Kept the files beside it too (modules, conf folders ...) from $(short "$src")."
  say "A bar or shell config that lives elsewhere (Quickshell, Waybar ...) is not copied: install that the way the rice says."
}

# ------------------------------------------------------------------------------------------------ recording what an installer changes
# Places an installer typically writes to. Looked at BEFORE and AFTER it runs; the difference is the rice.
# Skipped: this script's own folders, backup folders, browsers / chat apps / editors (their files change all the time), caches, logs.
TRACK_ROOTS=("$HOME/.config" "$HOME/.local/share" "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.themes" "$HOME/.icons" "$HOME/.fonts" "$HOME/.cargo/bin")
track_skip=( -path "$RICE" -o -path "$STORE" -o -path "$HYPR/backup-*" -o -name .git -o -name node_modules -o -name __pycache__
  -o -name BraveSoftware -o -name 'google-chrome*' -o -name chromium -o -name Code -o -name 'Code - OSS' -o -name discord -o -name Slack
  -o -name mozilla -o -name Steam -o -name Trash -o -name flatpak -o -name containers -o -name baloo -o -name dconf -o -name pulse
  -o -name '*[Cc]ache*' -o -name 'Local Storage' -o -name IndexedDB -o -name 'Service Worker' -o -name GPUCache -o -name 'Session Storage'
  -o -name recently-used.xbel -o -name '*.lock' -o -name '*.log' -o -name '.xsession-errors*' )

snap() {   # relative-to-HOME path <TAB> type <TAB> size <TAB> mtime, for the tracked places (+ the new top-level entries of ~ and ~/.cache)
  local r
  {
    for r in "${TRACK_ROOTS[@]}"; do
      [ -d "$r" ] || continue
      find "$r" -xdev -maxdepth 12 \( "${track_skip[@]}" \) -prune -o \( -type f -o -type l -o -type d \) -printf '%p\t%y\t%s\t%T@\n' 2>/dev/null
    done
    find "$HOME" -mindepth 1 -maxdepth 1 -printf '%p\td\t0\t0\n' 2>/dev/null
    [ -d "$HOME/.cache" ] && find "$HOME/.cache" -mindepth 1 -maxdepth 1 -printf '%p\td\t0\t0\n' 2>/dev/null
  } | awk -F'\t' -v OFS='\t' -v h="$HOME/" 'index($1,h)==1 && $1 !~ /[\n]/ { $1=substr($1,length(h)+1); if ($1!="") print }' | LC_ALL=C sort -u -t$'\t' -k1,1
}

safe_rel() {   # a path we may remove or put back: inside ~, not ~ itself, not one of the folders everything lives in
  case "$1" in
    ""|/*|..|../*|*/..|*/../*|.|./*) return 1 ;;
    .config|.local|.local/share|.local/bin|.local/lib|.local/state|.cache|.ssh|.gnupg|.themes|.icons|.fonts|.cargo|.config/Halcyon|.config/hypr-rices|.config/hypr|Downloads|Documents|Desktop|Pictures|Music|Videos|Public|Templates) return 1 ;;
    .config/Halcyon/*|.config/hypr-rices/*|.config/hypr/backup-*|.ssh/*|.gnupg/*) return 1 ;;
  esac
  return 0
}

diff_snaps() {   # diff_snaps PRE POST OUT_CREATED_TOPS OUT_REPLACED
  local pre="$1" post="$2" oc="$3" orp="$4" t rel ty
  declare -A isdir=() ; local -a created=()
  : > "$oc"; : > "$orp"
  while IFS=$'\t' read -r t rel ty; do
    [ -n "$rel" ] || continue
    if [ "$t" = C ]; then created+=("$rel"); [ "$ty" = d ] && isdir["$rel"]=1
    else safe_rel "$rel" && [ "$ty" != d ] && printf '%s\n' "$rel" >> "$orp"; fi
  done < <(awk -F'\t' -v OFS='\t' 'NR==FNR{ pre[$1]=$3 "\t" $4; next }
                                  !($1 in pre){ print "C", $1, $2; next }
                                  $2!="d" && pre[$1] != ($3 "\t" $4) { print "M", $1, $2 }' "$pre" "$post")
  local c d up skip
  for c in "${created[@]+"${created[@]}"}"; do
    safe_rel "$c" || continue
    skip=0; d="$c"
    while [ "$d" != . ] && [ "$d" != "" ]; do d="$(dirname "$d")"; [ "$d" = . ] && break; [ -n "${isdir[$d]+x}" ] && safe_rel "$d" && { skip=1; break; }; done
    [ "$skip" = 1 ] || printf '%s\n' "$c" >> "$oc"
  done
}

pacman_len() { [ -r /var/log/pacman.log ] && wc -l < /var/log/pacman.log || echo 0; }

prune_empty_parents() {   # prune_empty_parents REL : remove now-empty parent folders of REL, never a tracked root itself
  local d; d="$(dirname "$1")"
  while safe_rel "$d"; do rmdir "$HOME/$d" 2>/dev/null || break; d="$(dirname "$d")"; done
}

capture_overlay() {   # capture_overlay NAME : copy what is on disk now (tweaks you made included) into the rice's overlay
  local nm="$1" rd="$STORE/$1/$META" rel
  [ -d "$rd/overlay" ] || return 0
  while IFS= read -r rel; do
    [ -n "$rel" ] && safe_rel "$rel" && [ -e "$HOME/$rel" ] || [ -L "$HOME/$rel" ] || continue
    rm -rf -- "${rd:?}/overlay/$rel"; mkdir -p "$(dirname "$rd/overlay/$rel")"; cp -a "$HOME/$rel" "$rd/overlay/$rel" 2>/dev/null
  done < <(cat "$APPLIED_D/created" "$APPLIED_D/replaced" 2>/dev/null)
}

unapply_current() {   # undo the installed rice that is applied now: created things go, replaced files get their old content back
  [ -f "$APPLIED_D/name" ] || return 0
  local nm rel n=0 r=0; nm="$(cat "$APPLIED_D/name")"
  say "Undoing what '$nm' changed ..."
  capture_overlay "$nm"
  while IFS= read -r rel; do
    [ -n "$rel" ] && safe_rel "$rel" || continue
    if [ -e "$HOME/$rel" ] || [ -L "$HOME/$rel" ]; then rm -rf -- "${HOME:?}/$rel"; n=$((n + 1)); fi
    prune_empty_parents "$rel"
  done < "$APPLIED_D/created"
  while IFS= read -r rel; do
    [ -n "$rel" ] && safe_rel "$rel" || continue
    if [ -e "$APPLIED_D/pre/$rel" ] || [ -L "$APPLIED_D/pre/$rel" ]; then
      mkdir -p "$(dirname "$HOME/$rel")"; rm -rf -- "${HOME:?}/$rel"; cp -a "$APPLIED_D/pre/$rel" "$HOME/$rel" && r=$((r + 1))
    else warn "  could not restore $rel (no copy of the old one was kept); left as it is"; fi
  done < "$APPLIED_D/replaced"
  rm -rf -- "$APPLIED_D"
  command -v systemctl >/dev/null 2>&1 && systemctl --user daemon-reload >/dev/null 2>&1
  say "  removed $n new file/folder(s), restored $r changed file(s)."
}

apply_overlay() {   # apply_overlay NAME : put the rice's files back (what they replace is kept, so  unapply_current  can undo it)
  local nm="$1" rd="$STORE/$1/$META" ov rel
  ov="$rd/overlay"; [ -d "$ov" ] || die "'$nm' has no saved files (too big to keep): run its install.sh again (Add a rice)"
  rm -rf -- "$APPLIED_D"; mkdir -p "$APPLIED_D/pre"; : > "$APPLIED_D/created"; : > "$APPLIED_D/replaced"
  printf '%s\n' "$nm" > "$APPLIED_D/name"
  while IFS= read -r rel; do
    [ -n "$rel" ] && safe_rel "$rel" && { [ -e "$ov/$rel" ] || [ -L "$ov/$rel" ]; } || continue
    if [ -e "$HOME/$rel" ] || [ -L "$HOME/$rel" ]; then
      mkdir -p "$(dirname "$APPLIED_D/pre/$rel")"; cp -a "$HOME/$rel" "$APPLIED_D/pre/$rel"; printf '%s\n' "$rel" >> "$APPLIED_D/replaced"
      rm -rf -- "${HOME:?}/$rel"
    else printf '%s\n' "$rel" >> "$APPLIED_D/created"; fi
    mkdir -p "$(dirname "$HOME/$rel")"; cp -a "$ov/$rel" "$HOME/$rel"
  done < <(cat "$rd/created" "$rd/replaced" 2>/dev/null)
  command -v systemctl >/dev/null 2>&1 && systemctl --user daemon-reload >/dev/null 2>&1
}

remove_packages_in_terminal() {   # remove_packages_in_terminal PKG...  : pacman asks its own questions in a terminal window; nothing is answered for you
  local term_cmd='printf "Packages that appeared while this rice was installed:\n  %s\n\nThey may be needed by something else: pacman lists what it would remove and asks.\n\n" "$*"; sudo pacman -Rns -- "$@"; echo; read -n1 -r -p "Press any key to close "'
  if have_tty; then bash -c "$term_cmd" x "$@"
  else bash "$RICE/scripts/apps.sh" term-exec bash -c "$term_cmd" x "$@" >/dev/null 2>&1 & fi
}

cmd_install() {   # cmd_install NAME INSTALL_SH : run a rice's install.sh in a terminal (you answer everything), record what it changes
  local name="${1:-}" file="${2:-}"
  [ -n "$name" ] && [ -f "$file" ] || die "usage: rice-switch.sh install NAME /path/to/install.sh"
  name="$(safe_id "$name")"
  if ! have_tty; then
    bash "$RICE/scripts/apps.sh" term-exec bash -c 'bash "$1" install "$2" "$3"; echo; read -n1 -r -p "Press any key to close "' x "$0" "$name" "$file"
    return $?
  fi
  local dir; dir="$(dirname "$file")"
  say "Rice '$name': install.sh from $(short "$file")"
  say ""
  say "  This runs that script as you. Whatever it does, it does for real: it can write to your home folder, install packages"
  say "  (sudo) and change system files. Nothing is answered for you: every question it asks comes to you here."
  say "  What it changes in your home folder is recorded: Switch back / Delete in Settings undo it."
  local opts auto
  opts="$(grep -oE -- '--[a-z][a-z0-9-]+' "$file" 2>/dev/null | sort -u | tr '\n' ' ')"
  [ -n "$opts" ] && say "  Options it seems to know: $opts"
  auto="$(grep -nE -- '--noconfirm|--assume-yes|--yes\b|\byes \||[ =]-y( |$)|NONINTERACTIVE|DEBIAN_FRONTEND=noninteractive' "$file" 2>/dev/null | head -n 6)"
  if [ -n "$auto" ]; then
    say ""
    say "  WARNING: this installer answers some questions by itself (it has no prompt for them). Read before you go on:"
    printf '%s\n' "$auto" | sed 's/^/    line /'
  fi
  say ""
  local r extra=""
  read -r -p "  Read it first if you are not sure ($file). Run it now? Type yes to run: " r
  [ "$r" = yes ] || { say "Cancelled. Nothing was changed."; return 0; }
  read -r -p "  Options to give it (Enter = none, which is the safe default): " extra
  unapply_current
  stash_current ""
  local work; work="$(mktemp -d)" || die "no temp folder"
  snap > "$work/pre.snap"
  ( cd "$HOME" && awk -F'\t' '$2!="d" && $3<=2097152 {print $1}' "$work/pre.snap" | tar --ignore-failed-read -cf "$work/pre.tar" -T - 2>/dev/null )
  local pl0 mark; pl0="$(pacman_len)"; mark="$work/mark"; : > "$mark"; sleep 1
  say ""; say "--- running install.sh ---"
  local rc=0
  # no stdin tricks, no --yes: the terminal is its stdin. Variables that make tools skip their questions are cleared.
  # shellcheck disable=SC2086
  ( cd "$dir" && env -u CI -u NONINTERACTIVE -u DEBIAN_FRONTEND -u ASSUME_YES -u YES bash "$file" $extra ) || rc=$?
  say "--- install.sh finished (exit code $rc) ---"; say ""
  snap > "$work/post.snap"
  diff_snaps "$work/pre.snap" "$work/post.snap" "$work/created" "$work/replaced"
  local entry; entry="$(entry_of "$HYPR" || true)"
  local nc nr; nc=$(grep -c . "$work/created"); nr=$(grep -c . "$work/replaced")
  say "It created $nc new file(s)/folder(s) and changed $nr existing file(s) in your home folder."
  # keep a record even if it failed or placed no Hyprland config: it can still be undone
  local rd="$STORE/$name/$META"
  rm -rf -- "${STORE:?}/$name"; mkdir -p "$rd/overlay"
  cp "$work/created" "$rd/created"; cp "$work/replaced" "$rd/replaced"
  ( cd "$HOME" && cat "$rd/created" "$rd/replaced" | tar --ignore-failed-read -cf - -T - 2>/dev/null ) | tar -C "$rd/overlay" -xf - 2>/dev/null
  local kb; kb="$(du -sk "$rd/overlay" 2>/dev/null | cut -f1)"; kb="${kb:-0}"
  if [ "$kb" -gt 1048576 ]; then rm -rf -- "$rd/overlay"; say "  (over 1 GB: not kept; to use this rice again, run its install.sh again.)"; fi
  tail -n +"$((pl0 + 1))" /var/log/pacman.log 2>/dev/null | sed -n 's/.*\[ALPM\] installed \([^ ]*\) .*/\1/p' | sort -u > "$rd/packages"
  find /etc /usr/local /usr/share/wayland-sessions /usr/share/sddm /usr/lib/systemd/system -xdev -newer "$mark" -type f 2>/dev/null | head -n 200 > "$rd/system"
  # what is applied now = what the installer just left
  rm -rf -- "$APPLIED_D"; mkdir -p "$APPLIED_D/pre"
  cp "$work/created" "$APPLIED_D/created"; cp "$work/replaced" "$APPLIED_D/replaced"; printf '%s\n' "$name" > "$APPLIED_D/name"
  [ -s "$work/replaced" ] && tar -C "$APPLIED_D/pre" -xf "$work/pre.tar" -T "$work/replaced" 2>/dev/null
  rm -rf -- "$work"
  local np ns; np=$(grep -c . "$rd/packages"); ns=$(grep -c . "$rd/system")
  [ "$np" -gt 0 ] && say "  $np package(s) were installed while it ran (listed so Delete can offer to remove them)."
  [ "$ns" -gt 0 ] && say "  $ns system file(s) changed (/etc, /usr/local ...). Those need root: never touched by Switch back or Delete."
  if [ -z "$entry" ] || is_stub "$entry" || [ "$rc" -ne 0 ]; then
    if [ "$rc" -ne 0 ]; then warn "The installer exited with an error."; else warn "No Hyprland config was placed in $HYPR."; fi
    read -r -p "Undo everything it changed in your home folder, and drop this rice? [Y/n] " r
    case "$r" in ""|y|Y|yes) unapply_current; rm -rf -- "${STORE:?}/$name"; say "Undone."; return 1 ;; esac
    [ -n "$entry" ] && ! is_stub "$entry" || { say "Kept as it is. Switch back in Settings undoes it."; return 1; }
  fi
  cp -p "$entry" "$STORE/$name/$(basename "$entry")"
  mkdir -p "$STATE" && printf '%s\n' "own-$name" > "$ACTIVE_F"; rm -f "$PLACED_F"
  make_use_halcyon
  say ""
  say "Installed and saved rice '$name' ($STORE/$name)."
  say "Log out and log in again: the \"Hyprland\" session (and \"Halcyon\", while this rice is active) starts it. Back: Settings > Switch rice, or  use-halcyon ."
}

cmd_add_file() {   # cmd_add_file NAME FILE : the actual copy (or run install.sh)
  local name="$1" file="$2" dst base
  if [ "$(basename "$file")" = "install.sh" ]; then
    cmd_install "$name" "$file"
    return $?
  fi
  name="$(safe_id "$name")"
  base="$(basename "$file")"; case "$base" in hyprland.lua|hyprland.conf) ;; *) base=hyprland.conf; case "$file" in *.lua) base=hyprland.lua ;; esac ;; esac
  dst="$STORE/$name"; mkdir -p "$dst" && cp -p "$file" "$dst/$base" || { tell "Could not copy into $dst"; return 1; }
  say "Saved as rice '$name' ($dst/$base)."
  copy_rice_siblings "$(dirname "$file")" "$dst"
  tell "Added the rice '$name'. Switch to it from Settings, System, Switch rice."
}

cmd_add() {
  local name="${1:-}" file="${2:-}"
  if [ -z "$name" ]; then cmd_find; return; fi                                       # nothing given: the guided way
  if [ -z "$file" ]; then                                                            # a name only: the config in ~/.config/hypr now
    file="$(entry_of "$HYPR")" || die "no hyprland.lua / hyprland.conf in $HYPR"
    is_stub "$file" && die "the config in $HYPR is Halcyon's stub: give the file of your other rice:  rice-switch.sh add NAME /path/to/hyprland.conf  (or run  rice-switch.sh find)"
  fi
  [ -e "$file" ] || die "no such file or folder: $file"
  add_from "$file" "$name"
}

cmd_remove() {
  local raw="${1:-}" name target="" full_id="" rd
  [ -n "$raw" ] || die "usage: rice-switch.sh remove NAME"
  name="$(safe_id "$raw")"
  if [[ "$name" == backup-* ]] && [ -d "$HYPR/$name" ]; then
    target="$HYPR/$name"; full_id="$name"
  else
    name="${name#own-}"
    [ -d "$STORE/$name" ] || die "no rice called '$raw' (only ones you added or backup configs can be deleted)"
    target="$STORE/$name"; full_id="own-$name"
  fi
  rd="$target/$META"
  say "Delete '$name'."
  say "  Removes: its saved copy ($(short "$target"))"
  [ -d "$rd" ] && say "           and, if it is applied now, everything its install.sh put in your home folder (restoring files it replaced)."
  confirm "Delete it?" || { say "Cancelled."; return 0; }
  if [ "$(active)" = "$full_id" ] || { [ -f "$APPLIED_D/name" ] && [ "$(cat "$APPLIED_D/name")" = "$name" ]; }; then
    unapply_current
    if [ "$(active)" = "$full_id" ]; then
      stash_current ""                                   # the rice's own file / placed folders go (a saved copy still exists at this point)
      mkdir -p "$HYPR" && printf '%s\n' "$STUB" > "$HYPR/hyprland.lua"
      rm -f "$ACTIVE_F" "$PLACED_F"
      say "  Halcyon is the active rice again (log out and in to leave this rice's session)."
    fi
  fi
  local pk="" sysf=""
  [ -s "$rd/packages" ] && pk="$(tr '\n' ' ' < "$rd/packages")"
  [ -s "$rd/system" ] && sysf="$(cat "$rd/system")"
  rm -rf -- "$target" && say "Removed '$name'."
  if [ -n "$sysf" ]; then
    say ""; say "These system files were changed by its installer. They need root, so they are left alone:"
    printf '%s\n' "$sysf" | head -n 15 | sed 's/^/  /'
  fi
  if [ -n "$pk" ]; then
    say ""; say "Packages that came with it: $pk"
    # shellcheck disable=SC2086
    remove_packages_in_terminal $pk
    say "A terminal asks whether to remove them (pacman shows what would go). Close it to keep them."
  fi
}

# ------------------------------------------------------------------------------------------------ run
cmd="${1:-list}"; [ $# -gt 0 ] && shift
YES=0; NOLOGOUT=0; args=()
for a in "$@"; do case "$a" in --yes|-y) YES=1 ;; --no-logout) NOLOGOUT=1 ;; *) args+=("$a") ;; esac; done
set -- "${args[@]+"${args[@]}"}"

case "$cmd" in
  list|ls)   cmd_list ;;
  json)      cmd_json ;;
  active)    active ;;
  use|switch) cmd_use "${1:-}" ;;
  back|halcyon) cmd_back ;;
  add)       cmd_add "${1:-}" "${2:-}" ;;
  install)   cmd_install "${1:-}" "${2:-}" ;;
  find)      cmd_find "$@" ;;
  folder)    cmd_folder ;;
  open)      cmd_open "${1:-find}" ;;
  scan)      cmd_scan "$@" ;;
  remove|rm) cmd_remove "${1:-}" ;;
  -h|--help|help) sed -n 2,34p "$0" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command '$cmd' (list | json | use | back | find | folder | scan | add | install | remove | active)" ;;
esac
