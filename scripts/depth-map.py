#!/usr/bin/env python3
"""Make the depth map for one wallpaper and compile the parallax shader.

    python3 depth-map.py /path/to/picture.jpg

Needs python-pytorch, python-transformers, python-pillow and qsb (qt6-shadertools).
The first run downloads the small Depth Anything V2 model.
"""
import hashlib, os, shutil, subprocess, sys
from pathlib import Path

if len(sys.argv) != 2 or not os.path.isfile(sys.argv[1]):
    sys.exit(__doc__)
picture = os.path.abspath(sys.argv[1])
cache = Path.home() / ".cache" / "halcyon"
(cache / "depth").mkdir(parents=True, exist_ok=True)

qsb = shutil.which("qsb") or shutil.which("qsb-qt6") or "/usr/lib/qt6/bin/qsb"
if not os.path.exists(qsb):
    sys.exit("qsb not found. Install qt6-shadertools and run this again.")
frag = Path(__file__).resolve().parent.parent / "quickshell" / "island" / "depth.frag"
subprocess.run([qsb, "--qt6", "-o", str(cache / "depth.frag.qsb"), str(frag)], check=True)

from PIL import Image, ImageFilter
from transformers import pipeline

image = Image.open(picture).convert("RGB")
depth = pipeline("depth-estimation", model="depth-anything/Depth-Anything-V2-Small-hf")(image)["depth"]
# grow the near parts a little, then blur: without this, outlines leave a ghost copy when they move
depth = depth.convert("L").resize(image.size)
grow = max(3, image.width // 160) | 1
depth = depth.filter(ImageFilter.MaxFilter(grow)).filter(ImageFilter.GaussianBlur(max(2, image.width // 80)))
# the name matches Qt.md5(path) in Wallpaper.qml
out = cache / "depth" / (hashlib.md5(picture.encode()).hexdigest() + ".png")
depth.save(out)
print("Saved", out, "\nNow set Desktop builder > Wallpaper > 3D depth, then change wallpaper and back.")
