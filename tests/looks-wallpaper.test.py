"""Wardrobe: updating a look keeps its picture, even when that picture is the look's own copy (what wearing it set as the wallpaper);
and any look folder the Wardrobe lists can be deleted."""
import importlib.util, os, sys, tempfile

home = tempfile.mkdtemp()
os.environ["HOME"] = home
spec = importlib.util.spec_from_file_location("hl", os.path.join(os.path.dirname(__file__), "..", "scripts", "halcyon-looks.py"))
hl = importlib.util.module_from_spec(spec); spec.loader.exec_module(hl)

pic = os.path.join(home, "pic.png"); open(pic, "w").write("x")
d = os.path.join(hl.LOOKS, "my-look"); os.makedirs(d)
assert hl.keep_wallpaper(d, pic).get("file") == "wallpaper.png"
own = os.path.join(d, "wallpaper.png")
assert hl.keep_wallpaper(d, own).get("file") == "wallpaper.png" and os.path.exists(own), "update lost the picture"
print("ok   update keeps the look's own picture")

odd = os.path.join(hl.LOOKS, "Old Look 2"); os.makedirs(odd)
import json; json.dump({"name": "Old", "values": {}}, open(os.path.join(odd, "look.json"), "w"))
assert hl.cmd_delete("Old Look 2") == 0 and not os.path.exists(odd), "delete by folder name failed"
print("ok   delete works on any listed folder")
