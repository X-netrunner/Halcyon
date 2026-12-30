#!/usr/bin/env python3
"""Every island component the login screen uses must be in halcyon-greeter.sh's copy list: a missing one stops the login screen loading."""
import os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
ISL = "quickshell/island/"
sh = open("scripts/halcyon-greeter.sh").read()
own = re.search(r'OWN="([^"]*)"', sh)[1].split()
art = re.search(r'ART="([^"$]+)"', sh)[1].split() + re.search(r'LAYOUTS="([^"]*)"', sh)[1].split()
have, bad = set(own + art), []
for f in sorted(have):
    if not f.endswith(".qml"):
        continue
    src = open(("greeter/" if f in own else ISL) + f).read()
    code = re.sub(r"//[^\n]*", "", src)
    local = set(re.findall(r"\bcomponent\s+(\w+)\s*:", code))
    refs = {m + ".qml" for m in re.findall(r"(?<![\w.])([A-Z]\w+)\s*\{", code) if m not in local}
    refs |= set(re.findall(r'import\s+"([\w.-]+\.js)"', code))
    bad += [f"{f} needs {r}" for r in sorted(refs) if r not in have and os.path.exists(ISL + r)]
print("\n".join(bad) or "ok   the login screen gets every file it uses")
sys.exit(1 if bad else 0)
