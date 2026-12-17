#!/usr/bin/env python3
"""A plain copy updated by hand is recognised by its files: python3 tests/test_version_match.py"""
import importlib.util, os, shutil, subprocess, sys, tempfile

tmp = tempfile.mkdtemp()
os.environ["HOME"] = tmp
os.environ["HALCYON_DIR"] = rice = os.path.join(tmp, "rice")
here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("hv", os.path.join(here, "..", "scripts", "halcyon-versions.py"))
hv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hv)


def g(repo, *a):
    return subprocess.run(["git", "-C", repo, "-c", "user.name=t", "-c", "user.email=t@t", *a],
                          check=True, capture_output=True, text=True).stdout.strip()


repo = os.path.join(tmp, "work")
os.makedirs(os.path.join(repo, "scripts"))
g(repo, "init", "-q")
shas = []
for text in ("one\n", "two\n", "three\n"):
    with open(os.path.join(repo, "scripts", "halcyon-versions.py"), "w") as f:
        f.write(text)
    g(repo, "add", "-A")
    g(repo, "commit", "-qm", text.strip())
    shas.append(g(repo, "rev-parse", "HEAD"))

subprocess.run(["git", "clone", "-q", "--bare", repo, hv.cache_repo("halcyon")], check=True)  # the cache is a bare clone
os.makedirs(os.path.join(rice, "scripts"))
target = os.path.join(rice, "scripts", "halcyon-versions.py")
bad = 0
for text, want in (("two\n", shas[1]), ("three\n", shas[2]), ("my own edit\n", "")):
    with open(target, "w") as f:
        f.write(text)
    got = hv.matching_commit()
    if got != want:
        bad += 1
        print(f"FAIL {text!r}: {got!r} (want {want!r})")
# the whole status: an old record ("one") on files that are "two" is corrected and written back
os.makedirs(hv.HSTATE, exist_ok=True)
record = os.path.join(hv.HSTATE, "installed-commit")
with open(record, "w") as f:
    f.write(shas[0] + "\n")
with open(target, "w") as f:
    f.write("two\n")
st = hv.component_status("halcyon")
got = (st["installed"]["sha"], st["behind"], open(record).read().strip())
if got != (shas[1], 1, shas[1]):
    bad += 1
    print(f"FAIL status: {got!r}")
shutil.rmtree(tmp)
print("ok" if not bad else f"{bad} failed")
sys.exit(1 if bad else 0)
