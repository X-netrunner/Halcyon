"""Alive wallpaper, sway and ripple: find what may move and write its movement mask. Used by alive.py.

Grounding DINO tiny finds boxes for a fixed word list, SAM 2.1 outlines them (both Apache-2.0; SAM 3 is gated, so
other people could not download it). Mask PNG: R = type * 32, G = how far it may move, B = phase of that one thing.
numpy, Pillow, torch and transformers come from the private venv.
"""
import gc, json, os

TYPES = ["hair", "clothing", "leaves", "grass", "water", "clouds", "smoke"]       # ids 1..7, same order as depth.frag
WORDS = {"hair": "hair", "dress": "clothing", "skirt": "clothing", "cape": "clothing", "scarf": "clothing",
         "ribbon": "clothing",
         "jacket": "clothing", "coat": "clothing", "leaves": "leaves", "foliage": "leaves", "grass": "grass", "water": "water", "waves": "water",
         "cloud": "clouds", "smoke": "smoke"}
PROTECT = ["face", "hand", "car", "building"]                 # never deformed; bodies stay still as nothing names them
EDGED = ("hair", "clothing")          # only the outline and loose ends of these move
ANCHOR = {"hair": "top", "clothing": "top", "leaves": "bottom", "grass": "bottom", "smoke": "bottom"}
MIN_SCORE, PROTECT_SCORE, MIN_AREA = 0.30, 0.25, 0.003
COLOURS = [(255, 90, 90), (255, 180, 60), (90, 220, 90), (190, 230, 60), (60, 150, 255), (230, 230, 255), (190, 110, 255)]


def phrase_spans(ids, dot):
    """Token positions of each "phrase." in [CLS] a . b . [SEP]"""
    spans, cur = [], []
    for i in range(1, len(ids) - 1):
        if ids[i] == dot:
            spans.append(cur)
            cur = []
        else:
            cur.append(i)
    return spans


def nms(boxes, limit):
    """[(label, score, (x0, y0, x1, y1))] -> best first, near copies of the same label dropped."""
    def iou(a, b):
        inter = max(0, min(a[2], b[2]) - max(a[0], b[0])) * max(0, min(a[3], b[3]) - max(a[1], b[1]))
        union = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
        return inter / union if union > 0 else 0
    keep = []
    for b in sorted(boxes, key=lambda b: -b[1]):
        if all(b[0] != k[0] or iou(b[2], k[2]) < 0.7 for k in keep):
            keep.append(b)
    return keep[:limit]


def suggest(image, counts, person):
    """Settings that suit this picture. Plain rules on what was found and its colours; at most one weather effect."""
    import numpy as np
    hsv = np.asarray(image.resize((160, 90)).convert("HSV")).astype(float) / 255
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    light, colour = v.mean(), s.mean()
    pink = (((h > 0.88) | (h < 0.02)) & (s > 0.2) & (s < 0.65) & (v > 0.6)).mean()
    flame = ((h < 0.11) & (s > 0.7) & (v > 0.75)).mean()
    white = ((s < 0.15) & (v > 0.75)).mean()
    out = {"deskAlive%s" % k: False for k in ("Rain", "Fire", "Snow", "Petals", "Flies", "Fog", "Stars", "Drift", "Breath")}
    out.update(deskAliveBehind=bool(person))
    pick = None
    if flame > 0.04 and light < 0.5:
        pick = "Fire"
    elif light < 0.3:
        pick = "Flies" if any(k in counts for k in ("grass", "leaves")) else "Stars"
    elif white > 0.45:
        pick = "Snow"
    elif pink > 0.12:
        pick = "Petals"
    elif light < 0.5 and colour < 0.25 and "clouds" in counts:
        pick = "Rain"
    if pick:
        out["deskAlive" + pick] = True
    return out


def compose(things, protect, size, faces=(), image=None):
    """things: [(type name, bool mask)], protect: [bool mask], size (w, h) -> (RGB array, {type: count})."""
    import numpy as np
    from PIL import Image, ImageFilter
    w, h = size
    edge = max(2, w // 200)

    def filt(m, f):
        return np.asarray(Image.fromarray(m.astype(np.uint8) * 255).filter(f))

    blocked = np.zeros((h, w), bool)
    for m in protect:
        blocked |= m
    if blocked.any():
        blocked = filt(blocked, ImageFilter.MaxFilter(edge * 2 + 1)) > 127
    out = np.zeros((h, w, 3), np.uint8)
    counts, n = {}, 0
    if image is not None:                       # SAM's outline stops short of loose strands and hems
        things = [(k, wisps(image, m, blocked) if k in EDGED else m) for k, m in things]
    body = blocked.copy()                       # hair over a coat is not an outer edge
    for k, m in things:
        if k in EDGED:
            body |= m
    edged = []
    for kind, mask in sorted(things, key=lambda t: TYPES.index(t[0])):
        m = mask & ~blocked & (out[..., 0] == 0)
        if m.sum() < MIN_AREA * w * h:
            continue
        if kind in EDGED:
            far = from_faces(m, faces)
            if far is not None:                 # the face itself is blocked already
                ramp = 0.75 + 0.25 * np.clip(far * 1.6, 0, 1)    # every loose end, the far ones most
            else:                               # hangs from the top, but every outline may stir
                ys = np.nonzero(m.any(axis=1))[0]
                ramp = 0.75 + 0.25 * np.clip((np.arange(h) - ys[0]) / max(1, ys[-1] - ys[0]), 0, 1)[:, None]
            out[m, 0] = (TYPES.index(kind) + 1) * 32
            out[m, 2] = int((n * 0.618 % 1) * 255)
            edged.append((kind, m, np.broadcast_to(ramp, (h, w)).copy(), out[..., 2][m][0]))
            counts[kind] = counts.get(kind, 0) + 1
            n += 1
            continue
        inner = filt(m, ImageFilter.MinFilter(edge | 1))
        soft = np.asarray(Image.fromarray(inner).filter(ImageFilter.GaussianBlur(edge))).astype(float) * m
        ys = np.nonzero(m.any(axis=1))[0]
        rows = (np.arange(h) - ys[0]) / max(1, ys[-1] - ys[0])
        ramp = np.ones(h)
        far = from_faces(m, faces) if kind in ("hair", "clothing") else None
        if far is not None:                     # hair grows from the head, whichever way the head lies
            ramp = np.clip(far * 1.4, 0, 1)
            soft = soft * ramp * ramp * (3 - 2 * ramp)
            ramp = np.ones(h)
        elif kind in ANCHOR:                      # 0 at the base it hangs or grows from, full at the free end
            ramp = np.clip(rows if ANCHOR[kind] == "top" else 1 - rows, 0, 1)
            ramp = ramp * ramp * (3 - 2 * ramp)
        if kind == "leaves":                    # smooth height only: thin branches must not each move by their own amount
            soft, ramp = m * 255.0, np.clip(1 - rows, 0, 1) ** 1.5
        out[m, 0] = (TYPES.index(kind) + 1) * 32
        out[..., 1] = np.where(m, (soft * ramp[:, None]).astype(np.uint8), out[..., 1])
        out[m, 2] = int((n * 0.618 % 1) * 255)
        counts[kind] = counts.get(kind, 0) + 1
        n += 1
    spread(out, blocked, edge)
    rims(out, edged, body, blocked)
    return out, counts


def grow(m):
    """One pixel wider on every side."""
    g = m.copy()
    g[1:] |= m[:-1]
    g[:-1] |= m[1:]
    g[:, 1:] |= g[:, :-1].copy()
    g[:, :-1] |= g[:, 1:].copy()
    return g


def wisps(image, m, blocked):
    """Add what is joined to the mask and coloured like it rather than like what is behind: strands, ribbons, hems."""
    import numpy as np
    from PIL import Image, ImageFilter
    h, w = m.shape
    reach = max(8, w // 24)
    rgb = np.asarray(image.convert("RGB").resize((w, h))).astype(float)
    near = m.copy()
    for _ in range(reach):
        near = grow(near)

    def local(sel):      # mean colour of the selected pixels around each pixel
        blur = ImageFilter.BoxBlur(reach)
        weight = np.asarray(Image.fromarray(sel.astype(np.uint8) * 255).filter(blur)).astype(float)
        total = [np.asarray(Image.fromarray((rgb[..., c] * sel).astype(np.uint8)).filter(blur)) for c in range(3)]
        return np.stack(total, -1) * 255.0 / np.maximum(weight, 1)[..., None], weight > 2

    fg, has_fg = local(m)
    bg, has_bg = local(~near & ~blocked)
    to_fg = np.linalg.norm(rgb - fg, axis=-1)
    to_bg = np.linalg.norm(rgb - bg, axis=-1)
    like = near & ~blocked & has_fg & has_bg & (to_fg < 0.6 * to_bg) & (np.linalg.norm(fg - bg, axis=-1) > 40)
    out = m.copy()
    for _ in range(reach):
        out = out | (grow(out) & like)
    return out


def rims(out, edged, body, blocked):
    """Movement only in a band along the outline, and a little past it so the silhouette itself can change."""
    import numpy as np
    h, w = body.shape
    inward, outward = max(6, w // 50), max(6, w // 45)

    def fade(start, allowed, reach):      # 1 next to `start`, falling to 0 `reach` pixels away
        level = np.zeros((h, w))
        seen = start.copy()
        for i in range(reach):
            wider = grow(seen)
            level[wider & ~seen & allowed] = min(1.0, 2.0 * (reach - i) / reach)
            seen = wider
        return level

    inside = fade(~body, body, inward)
    for kind, m, ramp, phase in edged:
        out[m, 1] = (255 * inside * ramp)[m].astype(np.uint8)
    for kind, m, ramp, phase in edged:      # halos last, so one never takes another thing's pixels
        level = fade(m, ~body & ~blocked & (out[..., 0] == 0), outward)
        halo = level > 0
        tip = ramp.copy()                   # carry the ramp just outside the mask
        known = m.copy()
        for _ in range(outward):
            for axis in (0, 1):
                for step in (1, -1):
                    new = np.roll(known, step, axis) & ~known
                    tip[new] = np.roll(tip, step, axis)[new]
                    known |= new
        out[halo, 0] = (TYPES.index(kind) + 1) * 32
        out[halo, 1] = (255 * level * tip)[halo].astype(np.uint8)
        out[halo, 2] = phase


def from_faces(mask, faces):
    """0..1 per pixel: how far from a face this thing touches. None when it touches none."""
    import numpy as np
    from PIL import Image, ImageFilter
    h, w = mask.shape
    size = (max(1, w // 8), max(1, h // 8))

    def small(m):
        return np.asarray(Image.fromarray(m.astype(np.uint8) * 255).resize(size, Image.Resampling.BILINEAR)) > 40

    seen = np.zeros((size[1], size[0]), bool)
    for f in faces:
        seen |= small(f)
    body = small(mask)
    near = np.asarray(Image.fromarray(seen.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(5))) > 127
    if not (near & body).any():
        return None
    far = np.zeros(body.shape, float)
    step = 0
    while (body & ~near).any() and step < max(size):
        step += 1
        far[body & ~near] = step
        near = np.asarray(Image.fromarray(near.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(3))) > 127
    far /= max(1, step)
    return np.asarray(Image.fromarray((far * 255).astype(np.uint8)).resize((w, h), Image.Resampling.BILINEAR)) / 255


def spread(out, blocked, edge):
    """Let outlines move: carry each thing's label a little past its edge. Without this the pixels just outside are
    still, so the silhouette of hair or a tree never changes and only its inside shimmers."""
    import numpy as np
    from PIL import Image, ImageFilter
    reach = max(3, out.shape[1] // 80)
    taken = out[..., 0] > 0
    wide = [np.asarray(Image.fromarray(out[..., c]).filter(ImageFilter.MaxFilter(reach * 2 + 1))) for c in range(3)]
    soft = np.isin(wide[0], [(TYPES.index(k) + 1) * 32 for k in EDGED])
    band = (wide[0] > 0) & ~taken & ~blocked & ~soft
    # the strength just inside the old edge is eroded to nothing, so take it from a little further in
    inside = Image.fromarray(out[..., 1]).filter(ImageFilter.MaxFilter((reach + edge) * 2 + 1))
    inside = np.where(out[..., 0] == (TYPES.index("leaves") + 1) * 32, out[..., 1], np.asarray(inside))
    inside = np.where(wide[0] == (TYPES.index("leaves") + 1) * 32, np.maximum(wide[1], out[..., 1]), inside)
    for c in (0, 2):
        out[..., c] = np.where(band, wide[c], out[..., c])
    out[..., 1] = np.where(band | (taken & ~np.isin(out[..., 0], [(TYPES.index(k) + 1) * 32 for k in EDGED]) & (out[..., 1] < inside)), inside, out[..., 1])


def free(torch):
    gc.collect()
    if torch.cuda.is_available():
        torch.cuda.empty_cache()


def normalised(torch, image, size):
    from PIL import Image
    small = image.resize(size, Image.Resampling.BICUBIC)
    x = torch.frombuffer(bytearray(small.tobytes()), dtype=torch.uint8).view(size[1], size[0], 3)
    mean = torch.tensor([0.485, 0.456, 0.406])
    std = torch.tensor([0.229, 0.224, 0.225])
    return ((x.float() / 255 - mean) / std).permute(2, 0, 1).unsqueeze(0)


def find(torch, image, folder, device):
    from transformers import AutoTokenizer, GroundingDinoForObjectDetection
    tok = AutoTokenizer.from_pretrained(folder, local_files_only=True)
    model = GroundingDinoForObjectDetection.from_pretrained(folder, local_files_only=True).eval().to(device)
    w, h = image.size
    scale = min(800 / min(w, h), 1333 / max(w, h))
    x = normalised(torch, image, (round(w * scale), round(h * scale))).to(device)
    found = []
    for words in (list(WORDS), PROTECT, ["person"]):                # two prompts: fewer words mixed up with each other
        enc = tok(". ".join(words) + ".", return_tensors="pt").to(device)
        spans = phrase_spans(enc["input_ids"][0].tolist(), tok.convert_tokens_to_ids("."))
        with torch.inference_mode():
            r = model(pixel_values=x, **enc)
        prob = r.logits[0].float().sigmoid().cpu()
        boxes = r.pred_boxes[0].float().cpu().tolist()
        score = torch.stack([prob[:, s].max(dim=1).values for s in spans], dim=1)
        best, which = score.max(dim=1)
        here = []
        for (cx, cy, bw, bh), s, i in zip(boxes, best.tolist(), which.tolist()):
            if s >= (MIN_SCORE if words[0] == "hair" else PROTECT_SCORE) and bw * bh >= MIN_AREA:
                label = WORDS.get(words[i], words[i])
                here.append((label, s, (cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2)))
        found += nms(here, 24)
    return found


def outline(torch, image, boxes, folder, device):
    """boxes as fractions of the picture -> bool masks at the picture's size."""
    from transformers import Sam2Model
    model = Sam2Model.from_pretrained(folder, local_files_only=True).eval().to(device)
    x = normalised(torch, image, (1024, 1024)).to(device)
    b = (torch.tensor([boxes], dtype=torch.float32).clamp(0, 1) * 1024).to(device)
    with torch.inference_mode():
        low = model(pixel_values=x, input_boxes=b, multimask_output=False).pred_masks[0].float().cpu()
    w, h = image.size
    masks = []
    for one in low:
        big = torch.nn.functional.interpolate(one[None], (h, w), mode="bilinear", align_corners=False)[0, 0]
        masks.append((big > 0).numpy())
    return masks


def detect_to(picture, base, level, models, emit, partial, size=1280):
    """Write base.png (mask), base.jpg (preview) and base.json. Returns the {type: count} found."""
    import numpy as np
    import torch
    from PIL import Image
    image = Image.open(picture).convert("RGB")           # no EXIF rotation: QML shows the pixels as stored
    image.thumbnail((size, size))
    gpu = torch.cuda.is_available() and level != "cpu"
    steps = ([("cuda", "small"), ("cuda", "tiny")] if gpu else []) + [("cpu", "tiny")]
    found = None
    for i, (device, sam) in enumerate(steps):
        try:
            if found is None:
                emit("Finding what can move", "GPU" if device == "cuda" else "CPU", 0, 0)
                found = find(torch, image, str(models / "grounding-dino-tiny"), device)
                free(torch)                              # one model in memory at a time
            masks = []
            if found:
                emit("Outlining", f"SAM 2.1 {sam}", 0, 0)
                masks = outline(torch, image, [list(f[2]) for f in found], str(models / f"sam2.1-hiera-{sam}"), device)
                free(torch)
            break
        except (RuntimeError, MemoryError) as e:
            text = str(e).lower()
            if i == len(steps) - 1 or not (isinstance(e, MemoryError) or "out of memory" in text or "alloc" in text):
                raise
            e = None
        free(torch)
        emit("Out of memory", "Trying with less", 0, 0)
    emit("Saving", "", 0, 0)
    things = [(f[0], m) for f, m in zip(found, masks) if f[0] in TYPES]
    protect = [m for f, m in zip(found, masks) if f[0] in PROTECT]
    rgb, counts = compose(things, protect, image.size, [m for f, m in zip(found, masks) if f[0] == "face"], image)
    people = [m for f, m in zip(found, masks) if f[0] == "person"]
    subject = str(base) + ".subject.png"
    if people:
        from PIL import ImageFilter
        who = Image.fromarray(np.logical_or.reduce(people).astype(np.uint8) * 255)
        partial.append(subject + ".part")
        who.filter(ImageFilter.GaussianBlur(2)).save(subject + ".part", "PNG")
        os.replace(subject + ".part", subject)
    elif os.path.exists(subject):
        os.remove(subject)
    with open(str(base) + ".auto.json", "w") as f:
        json.dump(suggest(image, counts, bool(people)), f)
    preview = image.point(lambda v: v // 2)
    for n, kind in enumerate(TYPES):
        sel = Image.fromarray(((rgb[..., 0] == (n + 1) * 32) * 150).astype("uint8"))
        preview.paste(Image.new("RGB", image.size, COLOURS[n]), (0, 0), sel)
    preview.thumbnail((640, 640))
    for ext, save in ((".png", lambda p: Image.fromarray(rgb).save(p, "PNG")),
                      (".jpg", lambda p: preview.save(p, "JPEG", quality=85)),
                      (".json", lambda p: open(p, "w").write(json.dumps(counts)))):     # json last = complete
        tmp = str(base) + ext + ".part"
        partial.append(tmp)
        save(tmp)
        os.replace(tmp, str(base) + ext)
    return counts, "GPU" if device == "cuda" else "CPU"
