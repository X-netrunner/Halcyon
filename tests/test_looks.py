#!/usr/bin/env python3
"""Saved themes (scripts/halcyon-looks.py): save, apply (parts, removals, wallpaper copy), undo, rename, delete, export / import
(and the refusals). Runs against a fake state folder; --no-reload keeps it away from any real island."""
import io
import json
import os
import subprocess
import sys
import tarfile
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "scripts", "halcyon-looks.py")


class Looks(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.state = os.path.join(self.tmp.name, "island")
        os.makedirs(self.state)
        self.env = dict(os.environ, HALCYON_STATE=self.state, HOME=self.tmp.name)
        self.pic = os.path.join(self.tmp.name, "forest.png")
        with open(self.pic, "wb") as f:
            f.write(b"\x89PNG-forest")
        self.set_settings({"theme": "dark", "idleLock": 300, "profileName": "Ann", "opt": {
            "deskWidgetsOn": True, "deskWidgets": {"items": [{"uid": "a", "type": "clock"}]}, "stars": True,
            "deskBlur": 0.2, "wpSource": "local", "calId": "private-link"}, "hy": {"blurSize": 5, "sensitivity": 0.3}})
        with open(os.path.join(self.state, "wallpaper"), "w") as f:
            f.write("boot\n%s\n" % self.pic)

    def tearDown(self):
        self.tmp.cleanup()

    def set_settings(self, d):
        with open(os.path.join(self.state, "settings.json"), "w") as f:
            json.dump(d, f)

    def settings(self):
        with open(os.path.join(self.state, "settings.json")) as f:
            return json.load(f)

    def look(self, *args):
        r = subprocess.run([sys.executable, SCRIPT, "--no-reload"] + list(args), capture_output=True, text=True, env=self.env)
        return r.returncode, r.stdout, r.stderr

    def test_save_keeps_only_look_keys(self):
        rc, out, _ = self.look("save", "Forest Night")
        self.assertEqual(rc, 0)
        d = json.load(open(os.path.join(self.state, "looks", "forest-night", "look.json")))
        self.assertEqual(d["name"], "Forest Night")
        self.assertEqual(d["values"]["opt"]["stars"], True)
        self.assertEqual(d["values"]["top"]["theme"], "dark")
        self.assertEqual(d["values"]["hy"]["blurSize"], 5)
        # never part of a look
        flat = json.dumps(d["values"])
        for private in ("idleLock", "profileName", "calId", "private-link", "sensitivity"):
            self.assertNotIn(private, flat)
        self.assertTrue(os.path.isfile(os.path.join(self.state, "looks", "forest-night", "wallpaper.png")))

    def test_apply_restores_and_removes(self):
        self.look("save", "one")
        s = self.settings()
        s["theme"] = "light"
        s["opt"]["stars"] = False
        s["opt"]["deskBlur"] = 0.9
        s["opt"]["deskWidgets"] = {"items": []}
        s["opt"]["lockBg"] = "solid"          # not in the look file's values: it was absent when saved
        s["idleLock"] = 60
        self.set_settings(s)
        rc, out, _ = self.look("apply", "one")
        self.assertEqual(rc, 0, out)
        s = self.settings()
        self.assertEqual(s["theme"], "dark")
        self.assertEqual(s["opt"]["stars"], True)
        self.assertEqual(s["opt"]["deskBlur"], 0.2)
        self.assertEqual(len(s["opt"]["deskWidgets"]["items"]), 1)
        self.assertNotIn("lockBg", s["opt"])          # it did not exist when saved, so it is gone again
        self.assertEqual(s["idleLock"], 60)           # not a look key: untouched

    def test_parts_only_touch_that_part(self):
        self.look("save", "one")
        s = self.settings()
        s["theme"] = "light"
        s["opt"]["deskBlur"] = 0.9
        self.set_settings(s)
        rc, _, _ = self.look("apply", "one", "--parts", "widgets")
        self.assertEqual(rc, 0)
        s = self.settings()
        self.assertEqual(s["theme"], "light")
        self.assertEqual(s["opt"]["deskBlur"], 0.9)
        rc, _, err = self.look("apply", "one", "--parts", "nonsense")
        self.assertEqual(rc, 2)

    def test_undo(self):
        self.look("save", "one")
        s = self.settings()
        s["opt"]["stars"] = False
        self.set_settings(s)
        self.look("apply", "one")
        self.assertEqual(self.settings()["opt"]["stars"], True)
        rc, _, _ = self.look("undo")
        self.assertEqual(rc, 0)
        self.assertEqual(self.settings()["opt"]["stars"], False)
        # the hidden undo look is never listed
        _, out, _ = self.look("list", "--json")
        self.assertEqual([l["id"] for l in json.loads(out)["looks"]], ["one"])

    def test_wallpaper_copy_survives_deleting_the_original(self):
        self.look("save", "one")
        os.remove(self.pic)
        rc, out, _ = self.look("apply", "one")
        self.assertEqual(rc, 0)
        _, out, _ = self.look("list", "--json")
        self.assertTrue(json.loads(out)["looks"][0]["wallpaper"].endswith("wallpaper.png"))

    def test_rename_delete_and_missing(self):
        self.look("save", "one")
        self.assertEqual(self.look("rename", "one", "Two Words")[0], 0)
        _, out, _ = self.look("list", "--json")
        self.assertEqual(json.loads(out)["looks"][0]["id"], "two-words")
        self.assertEqual(self.look("apply", "one")[0], 3)
        self.assertEqual(self.look("delete", "two-words")[0], 0)
        self.assertEqual(self.look("delete", "two-words")[0], 3)
        self.assertEqual(self.look("save", "   ")[0], 2)

    def test_update_by_saving_the_same_name(self):
        self.look("save", "one")
        s = self.settings()
        s["opt"]["stars"] = False
        self.set_settings(s)
        self.look("save", "One")
        d = json.load(open(os.path.join(self.state, "looks", "one", "look.json")))
        self.assertEqual(d["values"]["opt"]["stars"], False)

    def test_export_import_roundtrip_and_refusals(self):
        self.look("save", "one")
        out = os.path.join(self.tmp.name, "one.tar.gz")
        self.assertEqual(self.look("export", "one", out)[0], 0)
        self.assertEqual(self.look("import", out, "--name", "Friend look")[0], 0)
        _, js, _ = self.look("list", "--json")
        self.assertEqual(sorted(l["id"] for l in json.loads(js)["looks"]), ["friend-look", "one"])
        # a hand-made file that carries a private setting and a path trick
        evil = os.path.join(self.tmp.name, "evil.tar.gz")
        with tarfile.open(evil, "w:gz") as t:
            data = json.dumps({"name": "evil", "parts": ["colours"], "values": {"top": {"theme": "dark", "idleLock": 1}, "opt": {}, "hy": {}}}).encode()
            ti = tarfile.TarInfo("look.json"); ti.size = len(data); t.addfile(ti, io.BytesIO(data))
        self.assertEqual(self.look("import", evil)[0], 0)
        d = json.load(open(os.path.join(self.state, "looks", "evil", "look.json")))
        self.assertEqual(d["values"]["top"], {"theme": "dark"})          # idleLock is not a look key: dropped
        bad = os.path.join(self.tmp.name, "bad.tar.gz")
        with tarfile.open(bad, "w:gz") as t:
            ti = tarfile.TarInfo("../../escape.txt"); ti.size = 1; t.addfile(ti, io.BytesIO(b"x"))
        self.assertEqual(self.look("import", bad)[0], 1)
        self.assertFalse(os.path.exists(os.path.join(self.tmp.name, "..", "escape.txt")))


if __name__ == "__main__":
    unittest.main()
