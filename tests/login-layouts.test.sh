#!/bin/sh
# Every file the login layouts need is in the island folder and is copied to the login screen by halcyon-greeter.sh (LAYOUTS), nothing more, nothing less.
cd "$(dirname "$0")/.." || exit 1
want=$(sed -n 's/^LAYOUTS="\([^"]*\)".*/\1/p' scripts/halcyon-greeter.sh)
[ -n "$want" ] || { echo "login-layouts: no LAYOUTS list in halcyon-greeter.sh"; exit 1; }
for f in $want; do [ -f "quickshell/island/$f" ] || { echo "login-layouts: $f is listed but missing in quickshell/island"; exit 1; }; done
# builder-only files: never copied to the login screen (they need the island's Glass, Chip ... which the greeter does not have)
builder="LoginBuilderWindow.qml LoginThumb.qml LoginClassicMock.qml"
for f in quickshell/island/Login*.qml; do
  b=$(basename "$f"); case " $builder " in *" $b "*) continue ;; esac
  case " $want " in *" $b "*) ;; *) echo "login-layouts: $b is not in LAYOUTS (the login screen would not get it)"; exit 1 ;; esac
done
# a layout file may use only what the greeter has: no Pal methods, no Settings, no Quickshell
if grep -nE 'import Quickshell|pal\.(box|cap)\(|Settings\.' quickshell/island/LoginState.qml quickshell/island/LoginLayer.qml quickshell/island/LoginField.qml quickshell/island/LoginAvatar.qml quickshell/island/LoginMenu.qml quickshell/island/LoginWords.qml quickshell/island/LoginInfo.qml quickshell/island/LoginHearth.qml quickshell/island/LoginLedger.qml quickshell/island/LoginConstellation.qml quickshell/island/LoginCustom.qml quickshell/island/LoginElement.qml quickshell/island/LoginCustom.js; then echo "login-layouts: a layout reaches for something the greeter does not have"; exit 1; fi
# the login screen runs commands in exactly two places (the remembered user / session, and the fixed power table); the layouts must add none
n=$(grep -c 'execDetached' greeter/shell.qml)
[ "$n" = 2 ] || { echo "login-layouts: greeter/shell.qml has $n execDetached calls, expected 2 (last.json and the fixed power table)"; exit 1; }
grep -q 'it.c)' greeter/shell.qml || { echo "login-layouts: the power command must come from the fixed table"; exit 1; }
# the only way to pick a layout from the environment is the preview
grep -n 'HALCYON_GREETER_LAYOUT' greeter/shell.qml | grep -q 'win.preview' || { echo "login-layouts: HALCYON_GREETER_LAYOUT must only work in preview mode"; exit 1; }
grep -q 'layoutNames.indexOf(lay) >= 0' greeter/shell.qml || { echo "login-layouts: the layout name is no longer checked against the fixed list"; exit 1; }
echo "login-layouts: ok"
