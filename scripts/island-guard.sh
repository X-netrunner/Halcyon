#!/usr/bin/env bash
# island-guard.sh: keep the last QML that loaded cleanly, and put it back when a new one does not.
# A typo in one .qml file makes Quickshell print "Type X unavailable" and run on with windows missing (it does not exit,
# so start-shell.sh's crash check never sees it). This is the safety net for that.
#
#   island-guard.sh bad LOG OFFSET              exit 0 (and print the lines) when LOG, from byte OFFSET on, holds a load-breaking error
#   island-guard.sh snapshot ISLAND GOOD        copy ISLAND's top-level *.qml, *.js and qmldir to GOOD
#   island-guard.sh rollback ISLAND GOOD BROKEN put GOOD back into ISLAND; what was there goes to BROKEN. Exit 1 when GOOD is empty
#
# Only the QML and JS files are touched (the part that can stop the island loading); scripts/, settings and data stay as they are.
set -u
LOAD_ERR='is not a type|Type [A-Za-z0-9_]+ unavailable|unavailable$|failed to import|could not resolve|expected token|unexpected token|syntax error|Cannot load|Failed to load configuration|Cannot assign to non-existent property'

top_files() { find "$1" -maxdepth 1 -type f \( -name '*.qml' -o -name '*.js' -o -name qmldir \) 2>/dev/null; }

case "${1:-}" in
  bad)
    log="${2:?log}"; off="${3:-0}"
    [ -f "$log" ] || exit 1
    size=$(stat -c %s "$log" 2>/dev/null || echo 0)
    [ "$size" -lt "$off" ] && off=0                      # the log was cut meanwhile
    hits=$(tail -c +"$((off + 1))" "$log" | grep -E "$LOAD_ERR" | head -n 6)
    [ -n "$hits" ] || exit 1
    printf '%s\n' "$hits"; exit 0 ;;
  snapshot)
    src="${2:?island}"; good="${3:?good}"
    [ -f "$src/shell.qml" ] || exit 1
    tmp="$good.tmp.$$"; rm -rf "$tmp"; mkdir -p "$tmp" || exit 1
    top_files "$src" | while IFS= read -r f; do cp -p "$f" "$tmp/"; done
    [ -f "$tmp/shell.qml" ] || { rm -rf "$tmp"; exit 1; }
    rm -rf "$good"; mv "$tmp" "$good" ;;
  rollback)
    dst="${2:?island}"; good="${3:?good}"; broken="${4:?broken}"
    [ -f "$good/shell.qml" ] || exit 1
    rm -rf "$broken"; mkdir -p "$broken"
    top_files "$dst" | while IFS= read -r f; do cp -p "$f" "$broken/"; done
    top_files "$dst" | while IFS= read -r f; do [ -f "$good/$(basename "$f")" ] || rm -f "$f"; done   # files the good copy did not have
    top_files "$good" | while IFS= read -r f; do cp -p "$f" "$dst/"; done ;;
  *) echo "usage: island-guard.sh bad LOG OFFSET | snapshot ISLAND GOOD | rollback ISLAND GOOD BROKEN" >&2; exit 2 ;;
esac
