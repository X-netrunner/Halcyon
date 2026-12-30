#!/usr/bin/env python3
"""Alive wallpaper worker. Prints one JSON object per line: stage, done, total, message (+ extras).

    alive.py plan  [--level auto|cpu|mid|high]          what a setup would download
    alive.py setup [--level ...]                        private venv + model (only after you agree)
    alive.py run PICTURE [--level ...] [--force]        depth map for one picture (offline)
    alive.py info | clear-cache | remove-models

total = 0 means "no measurable progress". Standard library only, except `depth`, which runs in the venv.
"""
import time
import argparse, fcntl, glob, hashlib, json, os, re, shutil, signal, subprocess, sys, urllib.request
from pathlib import Path

PIPELINE = "depth8"                     # bump when the output of the same picture would change
HOME = Path.home()
DATA = HOME / ".local/share/halcyon/alive"
VENV = DATA / "venv"
MODEL = DATA / "models/depth-anything-v2-small"
CACHE = HOME / ".cache/halcyon/alive"
SHADER = HOME / ".cache/halcyon/depth.frag.qsb"
FRAG = Path(__file__).resolve().parent.parent / "quickshell/island/depth.frag"
# Depth Anything V2 Small: Apache-2.0. Base / Large are CC-BY-NC-4.0, so they are not used.
REPO = "https://huggingface.co/depth-anything/Depth-Anything-V2-Small-hf/resolve/main/"
FILES = ["config.json", "preprocessor_config.json", "model.safetensors"]
# Sway and ripple (alive_motion.py), all Apache-2.0
SAM_FILES = ["config.json", "model.safetensors"]
MOTION = {
    "grounding-dino-tiny": ("IDEA-Research/grounding-dino-tiny",
                            ["config.json", "tokenizer_config.json", "tokenizer.json", "vocab.txt",
                             "special_tokens_map.json", "model.safetensors"]),
    "sam2.1-hiera-tiny": ("facebook/sam2.1-hiera-tiny", SAM_FILES),
    "sam2.1-hiera-small": ("facebook/sam2.1-hiera-small", SAM_FILES),
}
MOTION_BYTES = 1_050_000_000                       # about
MODEL_BYTES = 99_200_000
SIDE = {"cpu": 518, "mid": 756, "high": 1022}      # short side the model works at (multiples of 14)
GB = 1_000_000_000
EST = {"cpu": (0.4, 1.5), "cuda": (3.5, 8), "rocm": (6, 18)}   # packages: (download, on disk) in GB, rough
ROCM_INDEX = os.environ.get("HALCYON_ALIVE_ROCM_INDEX", "https://download.pytorch.org/whl/rocm7.14")

_child = None
_partial = []


def emit(stage, message="", done=0, total=0, **extra):
    print(json.dumps(dict(stage=stage, done=done, total=total, message=message, **extra)), flush=True)


class Fail(Exception):
    pass


def stop(signum=None, frame=None):
    """Cancel: take the children (pip and what it started) with us and leave no half files."""
    if _child and _child.poll() is None:
        try:
            os.killpg(_child.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    for p in _partial:
        Path(p).unlink(missing_ok=True)
    os._exit(130)


def child(cmd, on_line=None, env=None):
    global _child
    _child = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                              start_new_session=True, env=env)
    tail = []
    for line in _child.stdout:
        line = line.rstrip()
        tail = (tail + [line])[-15:]
        if on_line:
            on_line(line)
    if _child.wait() != 0:
        bad = [t for t in tail if "error" in t.lower()]
        raise Fail((bad or tail or ["unknown error"])[-1][:300])


# ---- hardware

def smi():
    try:
        return subprocess.run(["nvidia-smi", "--query-gpu=name,memory.total,memory.free", "--format=csv,noheader,nounits"],
                              capture_output=True, text=True, timeout=10, check=True).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def detect(nvidia=None, drm="/sys/class/drm", kfd="/dev/kfd"):
    """-> {"backend": cuda|rocm|cpu, "name", "total", "free"} (VRAM in MiB)."""
    found = []
    for line in (smi() if nvidia is None else nvidia).splitlines():
        p = [x.strip() for x in line.split(",")]
        if len(p) == 3 and p[1].isdigit() and p[2].isdigit():
            found.append({"backend": "cuda", "name": p[0], "total": int(p[1]), "free": int(p[2])})
    if not found and os.path.exists(kfd):
        for d in glob.glob(drm + "/card*/device"):
            def read(n, d=d):
                try:
                    return Path(d, n).read_text().strip()
                except OSError:
                    return ""
            total, used = read("mem_info_vram_total"), read("mem_info_vram_used")
            if read("vendor") == "0x1002" and total.isdigit():
                t = int(total) >> 20
                found.append({"backend": "rocm", "name": "AMD GPU", "total": t, "free": t - (int(used or 0) >> 20)})
    best = max(found, key=lambda g: g["total"], default=None)
    if not best or best["total"] < 3500:          # small cards and AMD integrated graphics: CPU
        return {"backend": "cpu", "name": "CPU", "total": 0, "free": 0}
    return best


def level_for(hw, override="auto"):
    if hw["backend"] == "cpu" or override == "cpu":
        return "cpu"
    if override in ("mid", "high"):
        return override
    return "high" if hw["total"] >= 7500 else "mid"


# Quality 1..4: depth model size, movement mask size, blink picture size. 0 = what suits this computer.
QUALITY = {1: (392, 960, 2048), 2: (518, 1280, 2560), 3: (756, 1600, 3072), 4: (1036, 1920, 3840)}
NAMES = {1: "Light", 2: "Balanced", 3: "Sharp", 4: "Max"}
# rough seconds for depth + movement + eyes before this computer has been timed (NOT measured)
GUESS = {"gpu": {1: 15, 2: 25, 3: 40, 4: 75}, "cpu": {1: 60, 2: 120, 3: 300, 4: 700}}
quality = 0


def recommended(hw):
    if hw["backend"] == "cpu":
        return 1
    return 2 if hw["total"] < 3500 else 3 if hw["total"] < 7500 else 4


def times():
    try:
        return json.loads((DATA / "times.json").read_text())
    except (OSError, ValueError):
        return {}


def timed(step, hw, started):
    """Remember how long a step really took, for the next estimate."""
    kind = "cpu" if hw["backend"] == "cpu" else "gpu"
    t = times()
    t.setdefault(f"{kind}{quality or recommended(hw)}", {})[step] = round(time.monotonic() - started, 1)
    DATA.mkdir(parents=True, exist_ok=True)
    (DATA / "times.json").write_text(json.dumps(t))


def quality_info():
    hw = detect()
    kind = "cpu" if hw["backend"] == "cpu" else "gpu"
    seen = times()
    levels = []
    for q in QUALITY:
        real = seen.get(f"{kind}{q}")
        levels.append({"q": q, "name": NAMES[q], "seconds": round(sum(real.values())) if real else GUESS[kind][q],
                       "measured": bool(real)})
    return {"recommended": recommended(hw), "gpu": kind == "gpu", "levels": levels}


def ladder(hw, level, side=None):
    """What to try, in order, when memory runs out."""
    cpu = [("cpu", 518), ("cpu", 392)]
    if level == "cpu" or hw["free"] < 1500:
        return cpu
    top = side or SIDE[level]
    sides = sorted({s for s in (top, 756 if top > 756 else top, 518, 392) if s <= top}, reverse=True)
    return [("cuda", s) for s in sides] + cpu[:1]      # ROCm also answers to "cuda" in torch


# ---- files

def key_for(picture):
    h = hashlib.sha256(f"{PIPELINE}q{quality or recommended(detect())}".encode())
    with open(picture, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def size_of(path):
    return sum(f.lstat().st_size for f in Path(path).rglob("*") if not f.is_dir()) if Path(path).exists() else 0


def installed():
    return (VENV / ".ready").is_file() and (VENV / "bin/python").exists() and all((MODEL / f).is_file() for f in FILES)


def motion_installed():
    return all((DATA / "models" / d / f).is_file() for d, (_, files) in MOTION.items() for f in files)


def find_qsb():
    q = shutil.which("qsb") or shutil.which("qsb-qt6") or "/usr/lib/qt6/bin/qsb"
    return q if os.path.exists(q) else None


def shader():
    if SHADER.exists() and SHADER.stat().st_mtime >= FRAG.stat().st_mtime:
        return
    qsb = find_qsb()
    if not qsb:
        raise Fail("The Qt shader compiler is missing. Install it (Arch: sudo pacman -S qt6-shadertools), then press Retry.")
    SHADER.parent.mkdir(parents=True, exist_ok=True)
    tmp = str(SHADER) + ".part"
    _partial.append(tmp)
    child([qsb, "--qt6", "-o", tmp, str(FRAG)])
    os.replace(tmp, SHADER)


def plan(override):
    hw = detect()
    level = level_for(hw, override)
    backend = "cpu" if level == "cpu" else hw["backend"]
    have_venv, have_model = (VENV / ".ready").is_file(), all((MODEL / f).is_file() for f in FILES)
    down, disk = (0, 0) if have_venv else EST[backend]
    model = 0 if have_model else MODEL_BYTES
    DATA.mkdir(parents=True, exist_ok=True)
    return {"hardware": hw, "level": level, "backend": backend, "download": int(down * GB) + model,
            "disk": int(disk * GB) + model, "free": shutil.disk_usage(DATA).free,
            "model": model, "missing": "" if find_qsb() else "qt6-shadertools (sudo pacman -S qt6-shadertools)"}


# ---- setup

PROGRESS = re.compile(r"^Progress (\d+) of (\d+)$")


def pip_parser():
    name = [""]

    def parse(line):
        line = line.strip()
        m = PROGRESS.match(line)
        if m:
            return ("Downloading packages", name[0], int(m[1]), int(m[2]))
        if line.startswith("Downloading "):
            name[0] = line.split()[1].rsplit("/", 1)[-1].split("-")[0]
        elif line.startswith("Installing collected packages"):
            return ("Installing packages", "This can take a few minutes", 0, 0)
        return None
    return parse


def pip(args, env):
    parse = pip_parser()

    def line(text):
        r = parse(text)
        if r:
            emit(r[0], r[1], r[2], r[3], unit="bytes")
    child([str(VENV / "bin/python"), "-m", "pip", "--disable-pip-version-check", "--no-cache-dir"] + args, line, env)


def fetch(name, folder=None, url=None):
    folder, url = folder or MODEL, url or REPO
    folder.mkdir(parents=True, exist_ok=True)
    dest, part = folder / name, folder / (name + ".part")
    if dest.is_file():
        return
    _partial.append(part)
    try:
        with urllib.request.urlopen(url + name, timeout=30) as r, open(part, "wb") as f:
            total, done = int(r.headers.get("Content-Length") or 0), 0
            for block in iter(lambda: r.read(1 << 19), b""):
                f.write(block)
                done += len(block)
                emit("Downloading the model", name, done, total, unit="bytes")
        if total and done != total:
            raise Fail("The model download stopped early. Check the connection and press Retry.")
    except OSError as e:
        part.unlink(missing_ok=True)
        raise Fail(f"Could not download {name}: {e}. Check the connection and press Retry.")
    os.replace(part, dest)


def setup_motion():
    if not installed():
        raise Fail("Set up Alive wallpaper first.")
    free = shutil.disk_usage(DATA).free
    if free < MOTION_BYTES + GB:
        raise Fail(f"Not enough disk space: about {(MOTION_BYTES + GB) / GB:.1f} GB needed, {free / GB:.1f} GB free.")
    for folder, (repo, files) in MOTION.items():
        for name in files:
            fetch(name, DATA / "models" / folder, f"https://huggingface.co/{repo}/resolve/main/")
    emit("done", "Ready", task="setup")


def setup(override):
    p = plan(override)
    if p["missing"]:
        raise Fail("First install " + p["missing"] + ", then press Retry.")
    if p["free"] < p["disk"] + GB:
        raise Fail(f"Not enough disk space: about {(p['disk'] + GB) / GB:.1f} GB needed, "
                   f"{p['free'] / GB:.1f} GB free. Free some space and press Retry.")
    MODEL.mkdir(parents=True, exist_ok=True)
    if not (VENV / ".ready").is_file():
        tmp = DATA / "tmp"                        # /tmp is often in RAM and too small for these wheels
        shutil.rmtree(tmp, ignore_errors=True)
        tmp.mkdir()
        env = dict(os.environ, TMPDIR=str(tmp))
        emit("Making the private Python environment")
        child([sys.executable, "-m", "venv", "--clear", str(VENV)], env=env)
        pip(["install", "-U", "pip"], env)        # --progress-bar raw needs pip 24.1+
        index = {"cpu": ["--index-url", "https://download.pytorch.org/whl/cpu"],
                 "rocm": ["--index-url", ROCM_INDEX], "cuda": []}[p["backend"]]
        pip(["install", "--progress-bar", "raw", "torch"] + index, env)
        pip(["install", "--progress-bar", "raw", "transformers", "pillow"], env)
        (VENV / ".ready").write_text(p["backend"])
        shutil.rmtree(tmp, ignore_errors=True)
    for name in FILES:
        fetch(name)
    shader()
    emit("done", "Ready", task="setup")


# ---- depth (venv python)

def depth(picture, out, level):
    emit("Loading the model", "", 0, 4)
    import torch
    from PIL import Image, ImageFilter
    from transformers import AutoModelForDepthEstimation

    hw = detect()
    if not torch.cuda.is_available():
        hw = dict(hw, backend="cpu", free=0)
        level = "cpu"
    image = Image.open(picture)
    image = image.convert("RGB")          # no EXIF rotation: QML shows the pixels as stored
    image.thumbnail((3840, 3840))
    mean = torch.tensor([0.485, 0.456, 0.406]).view(1, 3, 1, 1)
    std = torch.tensor([0.229, 0.224, 0.225]).view(1, 3, 1, 1)
    started = time.monotonic()
    side = QUALITY[quality or recommended(hw)][0]
    steps = ladder(hw, level, side)
    if level == "cpu":
        steps = [("cpu", side)] + [s for s in steps if s[1] < side]
    for i, (device, side) in enumerate(steps):
        try:
            model = AutoModelForDepthEstimation.from_pretrained(str(MODEL), local_files_only=True).eval().to(device)
            scale = side / min(image.size)
            if max(image.size) * scale > side * 2.5:      # very wide pictures
                scale = side * 2.5 / max(image.size)
            w, h = (max(14, round(v * scale / 14) * 14) for v in image.size)
            small = image.resize((w, h), Image.Resampling.BICUBIC)
            x = torch.frombuffer(bytearray(small.tobytes()), dtype=torch.uint8).view(h, w, 3)
            x = (x.permute(2, 0, 1).unsqueeze(0).float() / 255 - mean) / std
            emit("Finding depth", f"{'GPU' if device == 'cuda' else 'CPU'}, {side} px", 1, 4)
            with torch.inference_mode():
                d = model(pixel_values=x.to(device)).predicted_depth.float().cpu()
            break
        except (RuntimeError, MemoryError) as e:
            oom = isinstance(e, MemoryError) or "out of memory" in str(e).lower() or "alloc" in str(e).lower()
            if not oom or i == len(steps) - 1:
                raise Fail("Out of memory. Close other programs and press Retry." if oom else f"The model failed: {e}")
            model = None
            if torch.cuda.is_available():
                torch.cuda.empty_cache()
            emit("Out of memory", "Trying a smaller size", 1, 4)
    emit("Smoothing", "", 2, 4)
    d = d - d.min()
    d = (d / max(float(d.max()), 1e-6) * 255).byte()[0]
    grey = Image.frombytes("L", (d.shape[1], d.shape[0]), bytes(d.flatten().tolist()))
    grey = grey.resize(image.size, Image.Resampling.BICUBIC)
    # grow the near parts a little, then blur: without this, outlines leave a ghost copy when they move
    grey = grey.filter(ImageFilter.MaxFilter(max(3, image.width // 160) | 1))
    grey = grey.filter(ImageFilter.GaussianBlur(max(2, image.width // 80)))
    emit("Saving", "", 3, 4)
    tmp = out + ".part"
    _partial.append(tmp)
    grey.save(tmp, "PNG")
    os.replace(tmp, out)
    timed("depth", hw, started)
    emit("done", f"Made on the {'GPU' if device == 'cuda' else 'CPU'} at {side} px", 4, 4, task="run", path=out)


def run(picture, override, force):
    picture = os.path.abspath(picture)
    if not re.search(r"\.(jpe?g|png|webp|bmp|avif|tiff?)$", picture, re.I):
        emit("skipped", "Only still pictures can come alive")
        return
    if not os.path.isfile(picture):
        raise Fail("The wallpaper file is gone. Pick another one.")
    CACHE.mkdir(parents=True, exist_ok=True)
    out = str(CACHE / (key_for(picture) + ".png"))
    if not installed():
        emit("need_setup", "Needs a one-time download", plan=plan(override))
        return
    shader()
    if os.path.isfile(out) and not force:
        emit("done", "From the cache", task="run", path=out)
        return
    env = dict(os.environ, HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
    py = str(VENV / "bin/python")
    # same process id, so Cancel reaches the model directly
    os.execve(py, [py, os.path.abspath(__file__), "depth", picture, out, level_for(detect(), override)], env)


def motion_base(picture):
    return CACHE / (key_for(picture) + ".motion3")


def motion_done(base, how):
    counts = json.loads(Path(str(base) + ".json").read_text())
    auto, subject = Path(str(base) + ".auto.json"), str(base) + ".subject.png"
    emit("done", how if counts else "Nothing to move found: depth only", task="detect",
         types=[t for t in counts], path=str(base) + ".png", preview=str(base) + ".jpg",
         auto=json.loads(auto.read_text()) if auto.is_file() else None, subject=subject if os.path.isfile(subject) else "")


def detect_motion(picture, override, force):
    picture = os.path.abspath(picture)
    if not os.path.isfile(picture):
        raise Fail("The wallpaper file is gone. Pick another one.")
    if not (installed() and motion_installed()):
        emit("need_motion", "Needs one more download", download=MOTION_BYTES, free=shutil.disk_usage(DATA).free)
        return
    CACHE.mkdir(parents=True, exist_ok=True)
    base = motion_base(picture)
    if os.path.isfile(str(base) + ".json") and not force:
        motion_done(base, "Movement from the cache")
        return
    env = dict(os.environ, HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
    py = str(VENV / "bin/python")
    os.execve(py, [py, os.path.abspath(__file__), "detect-run", picture, str(base), level_for(detect(), override)], env)


def blink_done(base, how):
    data = json.loads(Path(base + ".json").read_text())
    n = data["ready"]
    emit("done", how if n else "No clear open eyes: nobody blinks", task="blink", people=data["people"],
         path=base + ".png", key=Path(base).name.split(".")[0][:16])


def blink(picture, override, force):
    picture = os.path.abspath(picture)
    if not os.path.isfile(picture):
        raise Fail("The wallpaper file is gone. Pick another one.")
    if level_for(detect(), override) == "cpu":
        emit("skipped", "Blinking needs a GPU (and Level not set to CPU)", task="blink")
        return
    if not (installed() and motion_installed()):
        emit("need_motion", "Needs one more download", download=MOTION_BYTES, free=shutil.disk_usage(DATA).free)
        return
    CACHE.mkdir(parents=True, exist_ok=True)
    base = str(CACHE / (key_for(picture) + ".blink2"))
    if os.path.isfile(base + ".json") and not force:
        blink_done(base, "Eyes from the cache")
        return
    env = dict(os.environ, HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
    py = str(VENV / "bin/python")
    os.execve(py, [py, os.path.abspath(__file__), "blink-run", picture, base], env)


def info():
    emit("info", cache=size_of(CACHE), models=size_of(MODEL) + size_of(VENV), installed=installed(), quality=quality_info())


def main(argv=None):
    a = argparse.ArgumentParser()
    a.add_argument("cmd", choices=["plan", "setup", "run", "depth", "detect", "detect-run", "blink", "blink-run", "info", "clear-cache", "remove-models"])
    a.add_argument("args", nargs="*")
    a.add_argument("--level", default="auto", choices=["auto", "cpu", "mid", "high"])
    a.add_argument("--force", action="store_true")
    a.add_argument("--quality", type=int, default=0, choices=[0, 1, 2, 3, 4])
    a.add_argument("--motion", action="store_true")
    o = a.parse_args(argv)
    global quality
    quality = o.quality
    if quality:
        os.environ["HALCYON_ALIVE_QUALITY"] = str(quality)      # kept across execve
    else:
        quality = int(os.environ.get("HALCYON_ALIVE_QUALITY", "0"))
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    lock = None
    try:
        if o.cmd in ("setup", "run", "depth", "detect", "detect-run", "blink", "blink-run", "clear-cache", "remove-models"):
            DATA.mkdir(parents=True, exist_ok=True)
            lock = open(DATA / "lock", "w")          # one job at a time (kept open across execve)
            if o.cmd not in ("depth", "detect-run", "blink-run"):
                os.set_inheritable(lock.fileno(), True)
                fcntl.flock(lock, fcntl.LOCK_EX)
                os.nice(10)
        if o.cmd == "plan":
            emit("plan", plan=plan(o.level))
        elif o.cmd == "setup":
            setup_motion() if o.motion else setup(o.level)
        elif o.cmd == "detect":
            detect_motion(o.args[0], o.level, o.force)
        elif o.cmd == "detect-run":
            sys.path.insert(0, str(Path(__file__).resolve().parent))
            import alive_motion
            hw, started = detect(), time.monotonic()
            _, device = alive_motion.detect_to(o.args[0], Path(o.args[1]), o.args[2], DATA / "models", emit, _partial,
                                               QUALITY[quality or recommended(hw)][1])
            timed("movement", hw, started)
            motion_done(o.args[1], f"Movement found on the {device}")
        elif o.cmd == "run":
            run(o.args[0], o.level, o.force)
        elif o.cmd == "depth":
            depth(o.args[0], o.args[1], o.args[2])
        elif o.cmd == "blink":
            blink(o.args[0], o.level, o.force)
        elif o.cmd == "blink-run":
            sys.path.insert(0, str(Path(__file__).resolve().parent))
            import alive_blink
            hw, started = detect(), time.monotonic()
            alive_blink.blink_to(o.args[0], o.args[1], DATA / "models", emit, _partial, QUALITY[quality or recommended(hw)][2])
            timed("eyes", hw, started)
            blink_done(o.args[1], "Eyes ready")
        elif o.cmd == "info":
            info()
        else:
            shutil.rmtree(CACHE if o.cmd == "clear-cache" else DATA / "models", ignore_errors=True)
            if o.cmd == "remove-models":
                shutil.rmtree(VENV, ignore_errors=True)
            info()
    except Fail as e:
        emit("error", str(e))
        return 1
    except Exception as e:                            # always tell the UI something
        emit("error", f"{type(e).__name__}: {e}"[:300] + ". Press Retry; if it repeats, use Remove models.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
