#!/usr/bin/env bash
# halcyon-shot.py: the screen freezes when Super + Shift + S is pressed (before the panel) and always lets go again.
# Fake wayfreeze / grim / slurp / quickshell, no compositor needed:  bash tests/shot-freeze.test.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd); S="$here/scripts/halcyon-shot.py"
T=$(mktemp -d); trap 'for p in $(cat "$T"/state/shot-freeze.pid 2>/dev/null); do kill "$p" 2>/dev/null; done; rm -rf "$T"' EXIT
export HOME="$T/home" HALCYON_STATE="$T/state" HALCYON_SHOT_DIR="$T/shots"; mkdir -p "$HOME" "$T/bin"
printf '#!/usr/bin/env bash\necho x >> "$HOME/wf.log"; trap "exit 0" TERM; while :; do sleep 0.1; done\n' > "$T/bin/wayfreeze"
printf '#!/usr/bin/env bash\necho x >> "$HOME/qs.log"; exit ${QS_FAIL:-0}\n' > "$T/bin/quickshell"
printf '#!/usr/bin/env bash\nexec cat >/dev/null\n' > "$T/bin/wl-copy"
printf '#!/usr/bin/env bash\nexit 0\n' > "$T/bin/notify-send"
printf '#!/usr/bin/env bash\necho "10,10 50x50"\n' > "$T/bin/slurp"
cat > "$T/bin/grim" <<'EOF2'
#!/usr/bin/env bash
pid=$(cat "$HALCYON_STATE/shot-freeze.pid" 2>/dev/null)
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then echo frozen > "$HOME/grim.state"; else echo live > "$HOME/grim.state"; fi
for a in "$@"; do last="$a"; done; if [ "$last" = "-" ]; then printf PNG; else printf PNG > "$last"; fi
EOF2
cat > "$T/bin/hyprctl" <<'EOF3'
#!/usr/bin/env bash
case "$1" in
  clients) cat <<'J'
[{"at":[0,0],"size":[1920,1080],"workspace":{"id":1},"class":"tiled-old","title":"a","floating":false,"focusHistoryID":3,"mapped":true,"hidden":false},
 {"at":[100,100],"size":[800,600],"workspace":{"id":1},"class":"tiled-new","title":"b","floating":false,"focusHistoryID":0,"mapped":true,"hidden":false},
 {"at":[300,300],"size":[400,300],"workspace":{"id":1},"class":"float","title":"c","floating":true,"focusHistoryID":5,"mapped":true,"hidden":false},
 {"at":[0,0],"size":[500,500],"workspace":{"id":7},"class":"other-ws","title":"d","floating":false,"focusHistoryID":1,"mapped":true,"hidden":false},
 {"at":[0,0],"size":[500,500],"workspace":{"id":1},"class":"hidden","title":"e","floating":false,"focusHistoryID":2,"mapped":true,"hidden":true}]
J
  ;;
  monitors) echo '[{"name":"DP-1","focused":true,"activeWorkspace":{"id":1},"specialWorkspace":{"id":0}}]' ;;
esac
EOF3
chmod +x "$T/bin/"*; export PATH="$T/bin:$PATH"
fails=0; n=0
check() { n=$((n+1)); if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; fails=$((fails+1)); fi; }
st() { local pid; pid=$(cat "$HALCYON_STATE/shot-freeze.pid" 2>/dev/null); if [ -n "$pid" ] && [ -d "/proc/$pid" ] && ! grep -q '^State:.*Z' "/proc/$pid/status"; then echo frozen; else echo live; fi; }
calls() { [ -f "$HOME/$1" ] && wc -l < "$HOME/$1" | tr -d ' ' || echo 0; }

python3 "$S" panel;               check "panel freezes, then opens the panel" "frozen 1" "$(st) $(calls qs.log)"
python3 "$S" panel;               check "second press: still one freeze, panel toggled" "frozen 1 2" "$(st) $(calls wf.log) $(calls qs.log)"
python3 "$S" unfreeze; sleep .2;  check "unfreeze (panel closed with Esc)" live "$(st)"
python3 "$S" panel; python3 "$S" full copy; sleep .2
check "Full screen takes the frozen picture, then lets go" "frozen live" "$(cat "$HOME/grim.state") $(st)"
python3 "$S" region save; sleep .2
check "Region freezes by itself when the panel did not" "frozen live 1" "$(cat "$HOME/grim.state") $(st) $(ls "$T/shots" | wc -l | tr -d ' ')"
python3 "$S" panel; cp "$T/bin/slurp" "$T/slurp.ok"; printf '#!/usr/bin/env bash\nexit 1\n' > "$T/bin/slurp"
python3 "$S" region; sleep .2;    check "cancelled selection lets go, no file" "live 1" "$(st) $(ls "$T/shots" | wc -l | tr -d ' ')"
cp "$T/slurp.ok" "$T/bin/slurp"
python3 "$S" panel; python3 "$S" window; sleep .2; check "nothing to pick lets go" live "$(st)"
f1=$(ls "$T/shots" | wc -l | tr -d ' ')
QS_FAIL=1 python3 "$S" panel; rc=$?; sleep .2; check "no panel running: the default capture is picked with slurp, the screen lets go" "0 live $((f1+1))" "$rc $(st) $(ls "$T/shots" | wc -l | tr -d ' ')"
mv "$T/bin/slurp" "$T/slurp.off2"
QS_FAIL=1 python3 "$S" panel; rc=$?; sleep .2; check "no panel and no slurp: never leave it frozen" "1 live" "$rc $(st)"
mv "$T/slurp.off2" "$T/bin/slurp"
python3 "$S" panel; kill -9 "$(cat "$HALCYON_STATE/shot-freeze.pid")"; sleep .2; python3 "$S" panel
check "a dead freeze (stale pid) is replaced" frozen "$(st)"; python3 "$S" unfreeze; sleep .2
mv "$T/bin/wayfreeze" "$T/bin/wf.off"; python3 "$S" panel; rc=$?
check "without wayfreeze the panel still opens" "0 live" "$rc $(st)"
# the capture Super + Shift + S has armed when the menu opens (set in the menu: "Start with")
mv "$T/bin/wf.off" "$T/bin/wayfreeze"; python3 "$S" unfreeze; sleep .2
q0=$(calls qs.log); f0=$(ls "$T/shots" | wc -l | tr -d ' ')
conf() { python3 "$S" conf | python3 -c "import json,sys; print(json.load(sys.stdin)['$1'])"; }
check "start defaults to region" region "$(conf start)"
python3 "$S" set start window; check "set start window is remembered" window "$(conf start)"
python3 "$S" set start panel 2>/dev/null; check "the old value panel is refused now (exit 2)" 2 "$?"
printf '{"start": "panel", "action": "copy"}' > "$HALCYON_STATE/shot.json"
check "an old saved start of panel reads as region" region "$(conf start)"
python3 "$S" set start full; python3 "$S" panel; sleep .2
check "start=full: the menu opens (no capture by itself), the screen stays frozen for it" "$((q0+1)) $f0 frozen" "$(calls qs.log) $(ls "$T/shots" | wc -l | tr -d ' ') $(st)"
python3 "$S" unfreeze; sleep .2

# the panel picked the area itself: grab
python3 "$S" panel; python3 "$S" grab save -g "10,20 300x200"; sleep .2
check "grab of a rectangle: frozen picture, file made, the screen lets go" "frozen $((f0+1)) live" "$(cat "$HOME/grim.state") $(ls "$T/shots" | wc -l | tr -d ' ') $(st)"
sleep 1.1; python3 "$S" grab save -o DP-1; check "grab of a whole screen" "$((f0+2))" "$(ls "$T/shots" | wc -l | tr -d ' ')"
python3 "$S" panel; python3 "$S" grab save -g "10,20 300x0"; rc=$?; sleep .2
check "an empty rectangle takes nothing and lets go" "0 $((f0+2)) live" "$rc $(ls "$T/shots" | wc -l | tr -d ' ') $(st)"
python3 "$S" panel; python3 "$S" grab save -g "10,20 300x200; touch $T/pwned" 2>/dev/null; rc=$?; sleep .2
check "a bad rectangle is refused (exit 2), nothing runs, the screen lets go" "2 no live" "$rc $([ -e "$T/pwned" ] && echo yes || echo no) $(st)"
python3 "$S" panel; python3 "$S" grab save -o "a b" 2>/dev/null; check "a bad output name is refused" 2 "$?"; python3 "$S" unfreeze; sleep .2
python3 "$S" grab bogus -g "1,1 5x5" 2>/dev/null; check "a bad action is refused" 2 "$?"
python3 "$S" panel; python3 "$S" grab copy -g "-1920,0 100x100"; rc=$?; sleep .2; check "a screen left of the origin (negative x) is fine" "0 live" "$rc $(st)"

# the window list for Window mode
b=$(python3 "$S" boxes)
check "boxes: visible windows only (not another workspace, not hidden), floating first, then most recently used" "float tiled-new tiled-old" "$(echo "$b" | python3 -c 'import json,sys; print(" ".join(w["label"].split(" ")[0] for w in json.load(sys.stdin)))')"
check "boxes: layout numbers" "300,300 400x300" "$(echo "$b" | python3 -c 'import json,sys; w=json.load(sys.stdin)[0]; print("%d,%d %dx%d" % (w["x"], w["y"], w["w"], w["h"]))')"
mkdir "$T/nohypr"; ln -s "$(command -v python3)" "$T/nohypr/python3"      # a PATH where no hyprctl exists, this computer's included
check "boxes without hyprctl: an empty list, not an error" "[]" "$(PATH="$T/nohypr" python3 "$S" boxes)"

python3 "$S" unfreeze; python3 "$S" set start region
echo; echo "$((n-fails))/$n passed"; [ "$fails" = 0 ]
