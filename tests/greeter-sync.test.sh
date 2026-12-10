#!/bin/bash
# sync writes the login layout into theme.json as DECORATION only: a layout name from the fixed list, nine booleans, two clamped numbers. A hostile
# settings.json (a path as the layout, strings as switches, numbers out of range, extra keys that try to name a user / session / command) must come
# out harmless. This runs the real python of scripts/halcyon-greeter.sh sync_theme in a throw-away HOME.
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
sed -n '/python3 - "\$VAR"/,/^PY$/p' scripts/halcyon-greeter.sh | sed '1d;$d' > "$tmp/sync.py"
[ -s "$tmp/sync.py" ] || { echo "greeter-sync: could not find the python in sync_theme"; exit 1; }
run() {   # $1 = the opt json
  rm -rf "$tmp/home" "$tmp/var"; mkdir -p "$tmp/home/.local/state/island" "$tmp/var"
  printf '{"opt": %s}' "$1" > "$tmp/home/.local/state/island/settings.json"
  HOME="$tmp/home" python3 "$tmp/sync.py" "$tmp/var" "$tmp/home" "$tmp/rice" >/dev/null 2>&1 || { echo "greeter-sync: sync failed for $1"; exit 1; }
}
get() { python3 -c "import json,sys; d=json.load(open('$tmp/var/theme.json')); print(json.dumps(eval(sys.argv[1]))) " "$1"; }
fail() { echo "greeter-sync: $1"; exit 1; }

run '{}'
[ "$(get 'd["loginLayout"]')" = '"classic"' ] || fail "default layout is not classic"
[ "$(get 'd["loginLook"]["clockScale"]')" = "1.0" ] || fail "default clock scale"
[ "$(get 'd["loginLook"]["dim"]')" = "-1" ] || fail "default dim"
[ "$(get 'd["loginParts"]["wifi"]')" = "false" ] || fail "wifi is off by default on the login screen"

run '{"loginLayout":"hearth","loginParts":{"clock":false,"wifi":true,"date":"yes","bogus":true},"loginLook":{"clockScale":9,"dim":5}}'
[ "$(get 'd["loginLayout"]')" = '"hearth"' ] || fail "a valid layout was not kept"
[ "$(get 'd["loginParts"]["clock"]')" = "false" ] || fail "a boolean part was not kept"
[ "$(get 'd["loginParts"]["wifi"]')" = "true" ] || fail "wifi on was not kept"
[ "$(get 'd["loginParts"]["date"]')" = "true" ] || fail "a non-boolean part must fall back to its default"
[ "$(get '"bogus" in d["loginParts"]')" = "false" ] || fail "an unknown part was written"
[ "$(get 'd["loginLook"]["clockScale"]')" = "1.5" ] || fail "clock scale not clamped to 1.5"
[ "$(get 'd["loginLook"]["dim"]')" = "0.9" ] || fail "dim not clamped to 0.9"

for bad in '"../../etc/passwd"' '"Hearth"' '"hearth; reboot"' '12' 'null' '["hearth"]' '"constellation "'; do
  run "{\"loginLayout\":$bad}"
  [ "$(get 'd["loginLayout"]')" = '"classic"' ] || fail "layout $bad was not turned into classic"
done
run '{"loginLook":{"clockScale":"huge","dim":-4}}'
[ "$(get 'd["loginLook"]["clockScale"]')" = "1.0" ] || fail "a text clock scale must fall back to 1"
[ "$(get 'd["loginLook"]["dim"]')" = "-1" ] || fail "a negative dim means the layout's own"
run '{"loginLook":{"dim":true,"clockScale":1e999}}'
[ "$(get 'd["loginLook"]["dim"]')" = "-1" ] || fail "a boolean dim must not count as a number"

# nothing that decides who logs in or what runs may be written
run '{"loginLayout":"ledger","loginUsers":["root"],"loginSession":"evil","loginCommand":"rm -rf /","loginParts":{"command":"x","exec":true}}'
[ "$(get 'isinstance(d["session"], bool)')" = "true" ] || fail "session must stay the existing on / off switch"
for k in users sessions command exec cmd; do
  [ "$(get "'$k' in d")" = "false" ] || fail "theme.json got a '$k' key"
done
grep -q "evil\|rm -rf\|root" "$tmp/var/theme.json" && fail "something from the hostile settings reached theme.json"
# the Custom layout: defaults identical to LoginCustom.js, hostile values cleaned, unknown pieces dropped
if command -v node >/dev/null 2>&1; then
  run '{}'
  node -e 'var s=require("fs").readFileSync("quickshell/island/LoginCustom.js","utf8").replace(/^\.pragma.*$/m,""); var LC=new Function(s+";return {norm:norm};")(); console.log(JSON.stringify(LC.norm(null)))' > "$tmp/js.json"
  python3 -c "import json,sys; a=json.load(open('$tmp/js.json')); b=json.load(open('$tmp/var/theme.json'))['loginCustom']; sys.exit(0 if a==b else 1)" || fail "LoginCustom.js and sync disagree on the Custom defaults"
fi
run '{"loginCustom":{"clock":{"x":9,"y":-3,"s":99,"font":"comic","col":"red","o":0,"up":"yes","on":false},"field":{"s":0.1,"v":"x"},"evil":{"on":true,"cmd":"rm"},"name":"x"}}'
[ "$(get 'd["loginCustom"]["clock"]["x"]')" = "1" ] || fail "custom x not clamped"
[ "$(get 'd["loginCustom"]["clock"]["y"]')" = "0" ] || fail "custom y not clamped"
[ "$(get 'd["loginCustom"]["clock"]["s"]')" = "4" ] || fail "custom size not clamped"
[ "$(get 'd["loginCustom"]["clock"]["font"]')" = '"serif"' ] || fail "a font that is not one of the three words was kept"
[ "$(get 'd["loginCustom"]["clock"]["col"]')" = '"text"' ] || fail "a colour that is not one of the three words was kept"
[ "$(get 'd["loginCustom"]["clock"]["o"]')" = "0.2" ] || fail "custom opacity not clamped"
[ "$(get 'd["loginCustom"]["clock"]["on"]')" = "false" ] || fail "a boolean piece switch was not kept"
[ "$(get 'd["loginCustom"]["field"]["s"]')" = "0.6" ] || fail "the box size is not clamped to 0.6"
[ "$(get 'd["loginCustom"]["field"]["v"]')" = '"pill"' ] || fail "a box style that is not pill / line was kept"
[ "$(get '"evil" in d["loginCustom"]')" = "false" ] || fail "an unknown custom piece was written"
grep -q "rm" "$tmp/var/theme.json" && grep -q '"cmd"' "$tmp/var/theme.json" && fail "a command-looking key reached theme.json"
echo "greeter-sync: ok"
