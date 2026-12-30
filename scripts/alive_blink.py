"""Alive wallpaper, blinking: find clear open eyes and make their closed lids once. Used by alive.py, GPU only.

Grounding DINO finds faces, then eyes inside each face; SAM 2.1 outlines them. The lid is filled from the skin
around the eye (no extra model) and gets a lash line. Anything doubtful does not blink, and a person with two eyes
blinks with both or not at all. Writes <base>.png (all lids, transparent elsewhere), <base>.pN.jpg (open | closed
preview per person) and <base>.json. numpy, Pillow, torch and transformers come from the private venv.
"""
import json, os
import numpy as np
from PIL import Image, ImageFilter

import alive_motion as M

MAX_PEOPLE = 4                  # the shader holds four


def grow(mask, n):
    return np.asarray(Image.fromarray(mask.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(n * 2 + 1))) > 127


def fill(rgb, known, start):
    """Smoothly continue the known pixels into the rest (Laplace). rgb float HxWx3."""
    out = np.where(known[..., None], rgb, start)
    for _ in range(max(rgb.shape[:2]) * 6):
        p = np.pad(out, ((1, 1), (1, 1), (0, 0)), mode="edge")
        mean = (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]) / 4
        out = np.where(known[..., None], rgb, mean)
    return out


def lashes(shape, box, outer):
    """Closed lid line with tapered, curled lashes, drawn 4x large and scaled down so it stays smooth.
    box: x0, y0, w, h of the open eye; outer: +1 / -1, the side the outer corner is on. -> coverage 0..1"""
    from PIL import ImageDraw
    x0, y0, w, h = box
    S = 4
    big = Image.new("L", (shape[1] * S, shape[0] * S), 0)
    pen = ImageDraw.Draw(big)

    def at(u):                                    # u -1..1 along the lid
        return np.array([x0 + (u + 1) / 2 * w, y0 + h * (0.55 + 0.20 * (1 - u * u))])

    def stroke(points, widths):
        for p, r in zip(points, widths):
            r = max(0.35, r) * S
            pen.ellipse([p[0] * S - r, p[1] * S - r, p[0] * S + r, p[1] * S + r], fill=255)

    thick = max(1.6, h * 0.12)
    us = np.linspace(-1, 1, max(40, w * 3))
    stroke([at(u) for u in us], [thick / 2 * (0.4 + 0.6 * (1 - u * u) + 0.25 * max(0.0, u * outer)) for u in us])
    for n, u in enumerate(np.linspace(-0.2, 0.95, 5)):
        u *= outer
        side = max(0.0, u * outer)                # longer towards the outer corner
        long = h * (0.08 + 0.18 * side) * (1.0, 0.75)[n % 2]
        a = at(u)
        b = a + np.array([outer * long * (0.15 + 0.75 * side), long * 0.55])
        c = a + np.array([outer * long * (0.35 + 1.0 * side), long * (0.95 - 0.35 * side)])
        t = np.linspace(0, 1, 40)[:, None]
        curve = (1 - t) ** 2 * a + 2 * (1 - t) * t * b + t ** 2 * c
        stroke(curve, thick * 0.26 * (1 - t[:, 0]) + 0.2)
    return np.asarray(big.resize((shape[1], shape[0]), Image.Resampling.LANCZOS), float) / 255


def lid(rgb, mask, nose=0):
    """One eye. rgb: uint8 crop with room around the eye, mask: bool, nose: 1 if the other eye is to the right, -1 left, 0 unknown -> (RGBA patch, "") or (None, why not)."""
    ys, xs = np.nonzero(mask)
    if len(xs) == 0:
        return None, "nothing found"
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    w, h = int(x1 - x0), int(y1 - y0)
    if w < 16 or h < 5:
        return None, "too small"
    if h / w < 0.22:
        return None, "not open"
    if len(xs) / (w * h) < 0.4:
        return None, "partly covered"
    img = rgb.astype(float)
    cover = grow(mask, max(2, round(h * 0.18)))            # lashes reach past the outline
    ring = grow(mask, max(4, round(h * 0.6))) & ~cover
    if ring.sum() < 20:
        return None, "no skin around it"
    # skin is judged on the cheek side: bangs and brows above an eye (usual in anime) are not "covering" it
    cheek = ring & (np.arange(mask.shape[0])[:, None] >= y0 + h * 3 // 4)
    cheek[:, :x0 + (w * 3 // 10 if nose > 0 else 0)] = False     # under the eye, nose side: side locks hang
    cheek[:, x1 - (w * 3 // 10 if nose < 0 else 0):] = False      # over the outer corner
    if cheek.sum() < 10:
        return None, "no skin around it"
    skin = np.median(img[cheek], axis=0)
    near = np.abs(img - skin).mean(axis=2) < 32
    if near[cheek].mean() < 0.6:
        return None, "covered or turned away"
    if np.abs(img[mask] - skin).mean() < 18:
        return None, "no open eye there"
    light = img.mean(axis=2)
    lit = (light > 0.6 * skin.mean()) & (np.abs(img - skin).mean(axis=2) < 75)      # not hair, not lashes
    filled = fill(img, lit & ~cover, skin)
    if np.abs(filled[cover].mean(axis=0) - skin).mean() > 30:
        return None, "the closed lid looked wrong"
    around = img[grow(mask, max(4, round(h * 0.4))) & ~cover & lit]
    if lit[grow(mask, max(4, round(h * 0.4))) & ~cover].mean() < 0.45:
        return None, "half in shadow or covered"
    if len(around) < 20 or np.abs(filled[cover].mean(axis=0) - np.median(around, axis=0)).mean() > 30:
        return None, "the closed lid looked wrong"
    grain = (img - np.asarray(Image.fromarray(rgb).filter(ImageFilter.GaussianBlur(1.5)), float))[ring & near]
    noise = np.random.default_rng(1).normal(0, min(5.0, 1.48 * float(np.median(np.abs(grain))) if len(grain) else 0), mask.shape)
    filled = filled + noise[..., None]
    # the lash colour, and which corner is the outer one (where the open eye has more lashes)
    dark = img[grow(mask, max(2, round(h * 0.2)))]          # with the lashes just outside the outline
    lum = dark.mean(axis=1)
    lash = dark[lum <= np.percentile(lum, 8)].mean(axis=0)
    old = grow(mask, max(2, round(h * 0.3))) & (img.mean(axis=2) < min(90.0, float(lash.mean()) + 30))
    if nose:
        outer = -nose
    else:
        outer = 1 if old[:, (x0 + x1) // 2:].sum() >= old[:, :(x0 + x1) // 2].sum() else -1
    ink = lashes(mask.shape, (int(x0), int(y0), w, h), outer)
    filled = filled * (1 - ink[..., None]) + lash * ink[..., None]
    # what lies over the eye (hair, glasses frames) stays on top: outside the outline, only paint skin and lashes
    cover = cover & (grow(mask, max(2, h // 10)) | near | (img.mean(axis=2) < 70))
    cover = cover | old | (ink > 0.05)                    # the open lashes go away, the closed ones show
    alpha = np.asarray(Image.fromarray(cover.astype(np.uint8) * 255).filter(ImageFilter.GaussianBlur(max(1, h * 0.06))))
    return np.dstack([np.clip(filled, 0, 255).astype(np.uint8), alpha]), ""


def tilt(mask):
    """Angle of the eye's long axis against level, in degrees (-90..90)."""
    ys, xs = np.nonzero(mask)
    if len(xs) < 5:
        return 0.0
    val, vec = np.linalg.eigh(np.cov(np.stack([xs, ys])))
    x, y = vec[:, int(np.argmax(val))]
    a = float(np.degrees(np.arctan2(y, x)))
    return a - 180 if a > 90 else a + 180 if a <= -90 else a


def lid_any(rgb, mask, nose=0, head=None):
    """lid() for heads that lie sideways or hang upside down: level the eye, close it, turn the patch back."""
    angle = tilt(mask) if head is None else head      # the line through both eyes is the steadier one
    if abs(angle) < 25:
        return (*lid(rgb, mask, nose), 0.0)
    h, w = mask.shape
    pad = max(h, w) // 2
    big = Image.fromarray(np.pad(rgb, ((pad, pad), (pad, pad), (0, 0)), mode="reflect"))
    big_mask = Image.fromarray(np.pad(mask, pad).astype(np.uint8) * 255)
    turns = []
    for a in (angle, angle + 180):                      # which way is the cheek? the flatter side of the eye
        r = np.asarray(big.rotate(a, Image.Resampling.BICUBIC, expand=True))
        m = np.asarray(big_mask.rotate(a, Image.Resampling.BILINEAR, expand=True)) > 127
        ys, xs = np.nonzero(m)
        below = r[ys.max() + 2:ys.max() + 2 + max(4, ys.max() - ys.min()), xs.min():xs.max() + 1].reshape(-1, 3).astype(float)
        rough = float(np.abs(below - np.median(below, axis=0)).mean()) if len(below) else 1e9
        turns.append((rough, a, r, m))
    _, a, r, m = min(turns, key=lambda t: t[0])
    patch, why = lid(r.copy(), m)
    if patch is None:
        return None, why, 0.0
    back = Image.fromarray(patch, "RGBA").rotate(-a, Image.Resampling.BICUBIC, expand=True)
    x, y = (back.width - w) // 2, (back.height - h) // 2
    return np.asarray(back.crop((x, y, x + w, y + h))), "", float((a + 180) % 360 - 180)


def shape(mask, angle):
    """Centre x, y, half length, half height of an eye, measured along its own tilt (degrees)."""
    ys, xs = np.nonzero(mask)
    c, s = np.cos(np.radians(angle)), np.sin(np.radians(angle))
    u, v = xs * c + ys * s, ys * c - xs * s
    mu, mv = (u.min() + u.max()) / 2, (v.min() + v.max()) / 2
    return float(mu * c - mv * s), float(mu * s + mv * c), float(np.ptp(u) + 1) / 2, float(np.ptp(v) + 1) / 2


def person(results):
    """results: [(width, patch or None, why)] of one face, at most two -> "" if this person may blink."""
    if not results:
        return "no eyes found"
    for _, patch, why in results:
        if patch is None:
            return why
    if len(results) == 2 and min(results[0][0], results[1][0]) < 0.45 * max(results[0][0], results[1][0]):
        return "turned away"
    return ""


def boxes_of(torch, model, tok, image, word, threshold, device):
    w, h = image.size
    scale = min(800 / min(w, h), 1333 / max(w, h))
    x = M.normalised(torch, image, (round(w * scale), round(h * scale))).to(device)
    enc = tok(word + ".", return_tensors="pt").to(device)
    spans = M.phrase_spans(enc["input_ids"][0].tolist(), tok.convert_tokens_to_ids("."))
    with torch.inference_mode():
        r = model(pixel_values=x, **enc)
    score = r.logits[0].float().sigmoid().cpu()[:, spans[0]].max(dim=1).values
    found = [(word, s, (cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2))
             for (cx, cy, bw, bh), s in zip(r.pred_boxes[0].float().cpu().tolist(), score.tolist()) if s >= threshold]
    return M.nms(found, 8)


def crop_of(image, box, pad):
    """box in fractions -> pixel crop with room around it."""
    w, h = image.size
    x0, y0, x1, y1 = box[0] * w, box[1] * h, box[2] * w, box[3] * h
    px, py = (x1 - x0) * pad, (y1 - y0) * pad
    return (max(0, int(x0 - px)), max(0, int(y0 - py)), min(w, int(x1 + px)), min(h, int(y1 + py)))


def find_eyes(torch, image, models, sam, emit):
    """-> [(face crop, [eye boxes as fractions of that crop], {index: mask})] per face."""
    from transformers import AutoTokenizer, GroundingDinoForObjectDetection
    folder = str(models / "grounding-dino-tiny")
    tok = AutoTokenizer.from_pretrained(folder, local_files_only=True)
    model = GroundingDinoForObjectDetection.from_pretrained(folder, local_files_only=True).eval().to("cuda")
    faces = boxes_of(torch, model, tok, image, "face", 0.25, "cuda") or [("face", 1.0, (0, 0, 1, 1))]
    people = []
    for i, face in enumerate(faces):
        emit("Looking for eyes", "", i, len(faces))
        crop = crop_of(image, face[2], 0.15)
        part = image.crop(crop)
        eyes = [e for e in boxes_of(torch, model, tok, part, "eye", 0.25, "cuda")
                if e[2][2] - e[2][0] < 0.45 and (e[2][2] - e[2][0]) * (e[2][3] - e[2][1]) < 0.12][:2]
        people.append((crop, [e[2] for e in eyes]))
    model = None
    M.free(torch)
    emit("Outlining", f"SAM 2.1 {sam}", 0, 0)
    out = []
    for crop, eyes in people:
        part = image.crop(crop)
        out.append((crop, eyes, M.outline(torch, part, [list(e) for e in eyes], str(models / f"sam2.1-hiera-{sam}"), "cuda") if eyes else []))
    return out


def build(image, people, base, partial):
    """people: [(face crop, eye boxes, eye masks in crop pixels)] -> writes the files, returns the json dict."""
    w, h = image.size
    layer = np.zeros((h, w, 4), np.uint8)
    listed = []

    def save(path, write):
        tmp = path + ".part"
        partial.append(tmp)
        write(tmp)
        os.replace(tmp, path)

    ready = 0
    for crop, boxes, masks in people:
        part = image.crop(crop)
        arr = np.asarray(part)
        results, areas, shapes = [], [], []
        head = None
        if len(boxes) == 2:
            a, b = (((q[0] + q[2]) / 2 * part.width, (q[1] + q[3]) / 2 * part.height) for q in boxes)
            head = float((np.degrees(np.arctan2(b[1] - a[1], b[0] - a[0])) + 90) % 180 - 90)
        for box, mask in zip(boxes, masks):
            eye = crop_of(part, box, 0.9)
            sub = np.asarray(mask)[eye[1]:eye[3], eye[0]:eye[2]]
            nose = 0 if len(boxes) != 2 else 1 if box[0] == min(b[0] for b in boxes) else -1
            patch, why, angle = lid_any(arr[eye[1]:eye[3], eye[0]:eye[2]], sub, nose, head)
            results.append(((box[2] - box[0]) * part.width, patch, why))
            areas.append(eye)
            if patch is not None:
                cx, cy, hw, hh = shape(sub, angle)
                shapes.append([(cx + eye[0] + crop[0]) / w, (cy + eye[1] + crop[1]) / h, hw / w, hh / w,
                               float(np.radians(angle))])
        why = person(results)
        if not why and ready >= MAX_PEOPLE:
            why = "only four people can blink"
        if why:
            if boxes:                                     # faces without any eyes are not worth listing
                listed.append({"why": why})
            continue
        ys, xs, closed = [], [], part.copy()
        for (_, patch, _), eye in zip(results, areas):
            piece = Image.fromarray(patch, "RGBA")
            closed.paste(piece, eye[:2], piece)
            x, y = eye[0] + crop[0], eye[1] + crop[1]
            seen = np.nonzero(patch[..., 3] > 8)
            ys += [y + seen[0].min(), y + seen[0].max() + 1]
            xs += [x + seen[1].min(), x + seen[1].max() + 1]
            whole = Image.fromarray(layer, "RGBA")
            whole.alpha_composite(piece, (x, y))
            layer = np.array(whole)
        view = crop_of(image, (min(xs) / w, min(ys) / h, max(xs) / w, max(ys) / h), 0.25)
        here = (view[0] - crop[0], view[1] - crop[1], view[2] - crop[0], view[3] - crop[1])
        a, b = part.crop(here), closed.crop(here)
        both = Image.new("RGB", (a.width * 2 + 8, a.height))
        both.paste(a, (0, 0))
        both.paste(b, (a.width + 8, 0))
        both = both.resize((640, max(1, round(both.height * 640 / both.width))), Image.Resampling.LANCZOS)
        name = f"{base}.p{ready}.jpg"
        save(name, lambda p: both.save(p, "JPEG", quality=90))
        listed.append({"why": "", "slot": ready, "preview": name, "eyes": shapes,
                       "rect": [float(min(xs) / w), float(min(ys) / h), float((max(xs) - min(xs)) / w), float((max(ys) - min(ys)) / h)]})
        ready += 1
    data = {"people": listed, "ready": ready}
    save(f"{base}.png", lambda p: Image.fromarray(layer, "RGBA").save(p, "PNG"))
    save(f"{base}.json", lambda p: open(p, "w").write(json.dumps(data)))      # json last = complete
    return data


def blink_to(picture, base, models, emit, partial, size=2560):
    import torch
    if not torch.cuda.is_available():
        raise RuntimeError("Blinking needs a GPU, and PyTorch sees none")
    image = Image.open(picture).convert("RGB")
    image.thumbnail((size, size))
    for sam in ("small", "tiny"):
        try:
            emit("Looking for faces", "GPU", 0, 0)
            people = find_eyes(torch, image, models, sam, emit)
            break
        except RuntimeError as e:
            if sam == "tiny" or "out of memory" not in str(e).lower():
                raise
        M.free(torch)
        emit("Out of memory", "Trying a smaller model", 0, 0)
    M.free(torch)
    emit("Closing the lids", "", 0, 0)
    return build(image, people, base, partial)
