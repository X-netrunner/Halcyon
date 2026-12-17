#!/usr/bin/env bash
# scripts/island-guard.sh: spots a load error in the log, keeps a good copy, puts it back. No Quickshell needed.
G="$(cd "$(dirname "$0")/.." && pwd)/scripts/island-guard.sh"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT; fails=0
ok() { if [ "$1" = 0 ]; then echo "ok   $2"; else echo "FAIL $2"; fails=$((fails + 1)); fi; }

# --- bad: only what came after the offset counts, and only load-breaking lines
printf 'old: Type Settings unavailable\n' > "$t/log"; off=$(stat -c %s "$t/log")
printf 'WARN: something harmless\nERROR: Cannot read property x of undefined\n' >> "$t/log"
bash "$G" bad "$t/log" "$off" >/dev/null; [ $? = 1 ]; ok $? "old errors and runtime warnings are not a load failure"
printf 'ERROR: file:///x/shell.qml:12:5: Type Settings unavailable\n' >> "$t/log"
bash "$G" bad "$t/log" "$off" >/dev/null; ok $? "a Type ... unavailable line is"
printf 'x\n' > "$t/log2"; printf 'Settings.qml:9: Expected token `,'"'"'\n' > "$t/log3"
bash "$G" bad "$t/log3" 0 >/dev/null; [ $? = 1 ]; ok $? "(an unrelated line does not match)"

# --- snapshot + rollback
mkdir -p "$t/island/scripts" && cd "$t/island" || exit 1
echo 'good shell' > shell.qml; echo 'good settings' > Settings.qml; echo 'fn' > A.js; echo keep > scripts/x.py; echo '{}' > data.json
bash "$G" snapshot "$t/island" "$t/good"; ok $? "snapshot succeeds"
[ -f "$t/good/Settings.qml" ] && [ ! -e "$t/good/scripts" ] && [ ! -e "$t/good/data.json" ]; ok $? "snapshot holds only qml / js / qmldir"
echo 'BROKEN {{{' > Settings.qml; echo 'new file' > New.qml
bash "$G" rollback "$t/island" "$t/good" "$t/broken"; ok $? "rollback succeeds"
grep -q 'good settings' Settings.qml; ok $? "the good Settings.qml is back"
[ ! -e New.qml ]; ok $? "a file the good copy did not have is removed"
grep -q 'BROKEN' "$t/broken/Settings.qml" && [ -f "$t/broken/New.qml" ]; ok $? "the broken copy is kept"
[ -f scripts/x.py ] && [ -f data.json ]; ok $? "scripts and data are untouched"
bash "$G" rollback "$t/island" "$t/nothing" "$t/b2" 2>/dev/null; [ $? = 1 ]; ok $? "no good copy: rollback says so and changes nothing"
bash "$G" snapshot "$t/empty" "$t/g2" 2>/dev/null; [ $? = 1 ]; ok $? "a folder without shell.qml is never snapshotted"
[ "$fails" = 0 ] && echo "island-guard: all ok" || { echo "$fails failed"; exit 1; }
