"""Turn chute.py's raw renders into the mod's sprites.

    python3 post_chute.py <render_dir> <mod_root> [<preview_dir>]

Stretches raw renders to Factorio's oblique look (64 px per tile, scale 0.5;
the shaft at 32 px per tile, scale 1), crops each to its pixels, lays out
animation sheets, writes graphics/v2/chute/*.png and
prototypes/v2/chute-sprites.lua (sizes and shifts), plus a preview composite
and contact sheets in <preview_dir>.
"""
import glob
import json
import os
import sys

from PIL import Image, ImageChops, ImageDraw

src, root = sys.argv[1], sys.argv[2]
prev_dir = sys.argv[3] if len(sys.argv) > 3 else os.path.join(src, "preview")
gfx = os.path.join(root, "graphics", "v2", "chute")
os.makedirs(gfx, exist_ok=True)
os.makedirs(prev_dir, exist_ok=True)

canvas = json.load(open(os.path.join(src, "canvas.json")))
C = canvas["canvas"]
PX = canvas["px"]
W = round((C["x1"] - C["x0"]) * PX)
H = round((C["u1"] - C["u0"]) * PX)
OX = -C["x0"] * PX
OY = C["u1"] * PX
SPR = {}


def stretch(path, w=W, h=H):
    im = Image.open(path).convert("RGBA")
    return im.resize((w, h), Image.LANCZOS)


def bbox(im, thr=2):
    a = im.split()[3].point(lambda v: 255 if v > thr else 0)
    return a.getbbox()


def even(box, w, h):
    l, t, r, b = box
    if (r - l) % 2:
        r = min(w, r + 1) if r < w else r
        if (r - l) % 2:
            l -= 1
    if (b - t) % 2:
        b = min(h, b + 1) if b < h else b
        if (b - t) % 2:
            t -= 1
    return l, t, r, b


def shift_of(box, ox, oy, px):
    l, t, r, b = box
    return round(((l + r) / 2 - ox) / px, 4), round(((t + b) / 2 - oy) / px, 4)


def save_static(name, im, shadow=False):
    if shadow:
        a = im.split()[3]
        im = Image.merge("RGBA", (Image.new("L", im.size, 0),) * 3 + (a,))
    box = even(bbox(im), W, H)
    crop = im.crop(box)
    crop.save(os.path.join(gfx, name + ".png"), optimize=True)
    sx, sy = shift_of(box, OX, OY, PX)
    SPR[name] = {"filename": "__diggy__/graphics/v2/chute/%s.png" % name, "width": crop.width, "height": crop.height,
                 "shift": [sx, sy], "scale": 0.5}
    print(name, crop.size, (sx, sy))
    return im


def save_sheet(name, frames, ox, oy, px, scale, max_side=4096):
    box = None
    for f in frames:
        b = bbox(f)
        if b is None:
            continue
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    box = even(box, frames[0].width, frames[0].height)
    fw, fh = box[2] - box[0], box[3] - box[1]
    n = len(frames)
    per_row = max(1, min(n, max_side // fw))
    rows = (n + per_row - 1) // per_row
    assert rows * fh <= max_side, (name, rows, fh)
    sheet = Image.new("RGBA", (per_row * fw, rows * fh), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.paste(f.crop(box), ((i % per_row) * fw, (i // per_row) * fh))
    sheet.save(os.path.join(gfx, name + ".png"), optimize=True)
    sx, sy = shift_of(box, ox, oy, px)
    SPR[name] = {"filename": "__diggy__/graphics/v2/chute/%s.png" % name, "width": fw, "height": fh,
                 "frame_count": n, "line_length": per_row, "shift": [sx, sy], "scale": scale}
    print(name, (fw, fh), n, per_row, (sx, sy))
    return box


ims = {}
raw = {}
for name in ("back", "front", "shadow"):
    p = os.path.join(src, name + "_raw.png")
    if os.path.exists(p):
        raw[name] = stretch(p)
# The engine draws shadows over the lower-object layer the structure sits on:
# keep the cast shadow off the structure itself (its sprites carry their own
# self-shadowing).
if "shadow" in raw and "back" in raw:
    sa = raw["shadow"].split()[3]
    cover = raw["back"].split()[3]
    if "front" in raw:
        cover = ImageChops.lighter(cover, raw["front"].split()[3])
    sa = ImageChops.multiply(sa, ImageChops.invert(cover))
    raw["shadow"].putalpha(sa)
for name in ("back", "front", "shadow"):
    if name in raw:
        ims[name] = save_static(name, raw[name], shadow=(name == "shadow"))

anim0 = {}
meta_p = os.path.join(src, "anim_meta.json")
if os.path.exists(meta_p):
    meta = json.load(open(meta_p))
    for g, info in meta.items():
        frames = [stretch(p) for p in sorted(glob.glob(os.path.join(src, "anim_%s_*_raw.png" % g)))]
        if not frames:
            continue
        save_sheet("anim-" + g.replace("_", "-"), frames, OX, OY, PX, 0.5)
        SPR["anim-" + g.replace("_", "-")]["layer"] = info["layer"]
        anim0[g] = (frames, info["layer"])

shaft = None
sm_p = os.path.join(src, "shaft_meta.json")
if os.path.exists(sm_p):
    sm = json.load(open(sm_p))
    sc = sm["canvas"]
    spx = sm["px"]
    sw = round((sc["x1"] - sc["x0"]) * spx)
    sh = round((sc["u1"] - sc["u0"]) * spx)
    frames = [stretch(p, sw, sh) for p in sorted(glob.glob(os.path.join(src, "shaft_*_raw.png")))]
    if frames:
        # Split the shaft: the haze is the per-pixel median over the loop (a
        # static, half-resolution sprite; the game pulses its tint), the dust
        # motes are what rises above it (a sparse animation that compresses).
        import numpy as np
        arr = np.stack([np.asarray(f, dtype=np.float32) for f in frames])
        haze = np.median(arr, axis=0)
        himg = Image.fromarray(np.clip(haze, 0, 255).astype(np.uint8), "RGBA")
        motes = []
        hl = haze[..., :3].max(axis=2)
        for f in arr:
            lum = f[..., :3].max(axis=2)
            m = np.clip((lum - hl - 6) * 4, 0, 255)
            out = np.zeros_like(f)
            out[..., :3] = f[..., :3]
            out[..., 3] = np.minimum(m, f[..., 3])
            out[out[..., 3] < 3] = 0
            motes.append(Image.fromarray(out.astype(np.uint8), "RGBA"))
        hbox = even(bbox(himg), sw, sh)
        hcrop = himg.crop(hbox)
        hsmall = hcrop.resize((hcrop.width // 2, hcrop.height // 2), Image.LANCZOS)
        hsmall.save(os.path.join(gfx, "haze.png"), optimize=True)
        sx, sy = shift_of(hbox, -sc["x0"] * spx, sc["u1"] * spx, spx)
        SPR["haze"] = {"filename": "__diggy__/graphics/v2/chute/haze.png", "width": hsmall.width, "height": hsmall.height,
                       "shift": [sx, sy], "scale": 2.0}
        save_sheet("shaft", motes, -sc["x0"] * spx, sc["u1"] * spx, spx, 1.0)
        shaft = ([Image.alpha_composite(himg, m) for m in motes], sc, spx)

icon_p = os.path.join(src, "icon_raw.png")
if os.path.exists(icon_p):
    ic = Image.open(icon_p).convert("RGBA")
    ic = ic.crop(even(bbox(ic), ic.width, ic.height))
    side = max(ic.size)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(ic, ((side - ic.width) // 2, (side - ic.height) // 2))
    sq.resize((256, 256), Image.LANCZOS).save(os.path.join(gfx, "technology.png"), optimize=True)
    # icon with 4 mipmaps side by side (64, 32, 16, 8)
    mips = Image.new("RGBA", (64 + 32 + 16 + 8, 64), (0, 0, 0, 0))
    x = 0
    for s in (64, 32, 16, 8):
        mips.paste(sq.resize((s, s), Image.LANCZOS), (x, 0))
        x += s
    mips.save(os.path.join(gfx, "icon.png"), optimize=True)
    SPR["icon"] = {"filename": "__diggy__/graphics/v2/chute/icon.png", "icon_size": 64, "mipmap_count": 4}
    SPR["technology"] = {"filename": "__diggy__/graphics/v2/chute/technology.png", "icon_size": 256}

# Sunlight pool on the opening floor: soft-edged warm square (additive).
import numpy as np
N = 256
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
u = np.abs(xx - (N - 1) / 2) / (N / 2)
v = np.abs(yy - (N - 1) / 2) / (N / 2)
d = np.maximum(u, v) * 0.75 + np.sqrt(u * u + v * v) * 0.25
k = np.clip((1.0 - d) / 0.35, 0, 1)
k = k * k * (3 - 2 * k)
streak = 0.9 + 0.1 * np.sin(xx * 0.09 + yy * 0.05) * np.sin(yy * 0.07)
a_ = np.clip(k * streak, 0, 1)
pool = np.zeros((N, N, 4), np.uint8)
pool[..., 0] = (255 * a_).astype(np.uint8)
pool[..., 1] = (236 * a_).astype(np.uint8)
pool[..., 2] = (196 * a_).astype(np.uint8)
pool[..., 3] = (255 * a_).astype(np.uint8)
Image.fromarray(pool, "RGBA").save(os.path.join(gfx, "sunpool.png"), optimize=True)
SPR["sunpool"] = {"filename": "__diggy__/graphics/v2/chute/sunpool.png", "width": N, "height": N,
                  "shift": [0.0, 0.0], "scale": 13.5 * 32 / N}

# merge with what an earlier partial run wrote
lua_path = os.path.join(root, "prototypes", "v2", "chute-sprites.lua")
old = {}
json_path = os.path.join(gfx, "sprites.json")
if os.path.exists(json_path):
    old = json.load(open(json_path))
old.update(SPR)
json.dump(old, open(json_path, "w"), indent=1, sort_keys=True)


def lua(v, ind=""):
    if isinstance(v, dict):
        inner = ind + "    "
        return "{\n" + "".join("%s%s = %s,\n" % (inner, k if k.replace("_", "").isalnum() and not k[0].isdigit() and "-" not in k else '["%s"]' % k, lua(v[k], inner)) for k in sorted(v)) + ind + "}"
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x) for x in v) + " }"
    if isinstance(v, str):
        return '"%s"' % v
    if isinstance(v, bool):
        return "true" if v else "false"
    return repr(v)


with open(lua_path, "w") as f:
    f.write("-- Generated by dev/spikes/space-age-v2/blender/post_chute.py from the\n")
    f.write("-- chute.py renders: sprite sizes and shifts. Do not edit by hand.\n")
    f.write("return " + lua(old) + "\n")
print("wrote", lua_path)


# ── preview composite: floor, shadow, back, anims, a silo stand-in, front, shaft
def preview():
    if "back" not in ims:
        return
    floor = Image.new("RGBA", (W, H), (58, 50, 44, 255))
    d = ImageDraw.Draw(floor)
    for gx in range(0, W, PX):
        d.line([(gx, 0), (gx, H)], fill=(52, 45, 40, 255))
    for gy in range(0, H, PX):
        d.line([(0, gy), (W, gy)], fill=(52, 45, 40, 255))
    out = floor
    if "shadow" in ims:
        sh = ims["shadow"]
        a = sh.split()[3].point(lambda v: int(v * 0.6))
        out = Image.composite(Image.new("RGBA", (W, H), (0, 0, 0, 255)), out, a)
    out = Image.alpha_composite(out, ims["back"])
    for g, (frames, lay) in anim0.items():
        if lay == "back":
            out = Image.alpha_composite(out, frames[0])
    # silo stand-in: a 9x9 grey block
    s = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(s).rectangle([OX - 4.5 * PX, OY - 4.5 * PX - 1.5 * PX, OX + 4.5 * PX, OY + 4.5 * PX], fill=(120, 120, 125, 200))
    out_silo = Image.alpha_composite(out, s)
    for img in (out, out_silo):
        pass
    res = []
    for base in (out, out_silo):
        o2 = base
        if "front" in ims:
            o2 = Image.alpha_composite(o2, ims["front"])
        for g, (frames, lay) in anim0.items():
            if lay == "front":
                o2 = Image.alpha_composite(o2, frames[0])
        if shaft:
            frames, sc, spx = shaft
            f = frames[0].resize((round(frames[0].width * PX / spx), round(frames[0].height * PX / spx)), Image.LANCZOS)
            layer_im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            px0 = round(OX + sc["x0"] * PX)
            py0 = round(OY - sc["u1"] * PX)
            layer_im.paste(f, (px0, py0))
            o2 = Image.alpha_composite(o2, layer_im)
        res.append(o2)
    res[0].save(os.path.join(prev_dir, "preview.png"))
    res[1].save(os.path.join(prev_dir, "preview_silo.png"))
    res[0].resize((W // 2, H // 2), Image.LANCZOS).save(os.path.join(prev_dir, "preview_small.png"))


def contact(name, frames, cols=8, bg=(40, 36, 33, 255)):
    box = None
    for f in frames:
        b = bbox(f)
        if b:
            box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    if not box:
        return
    fw, fh = box[2] - box[0], box[3] - box[1]
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * fw, rows * fh), bg)
    for i, f in enumerate(frames):
        tile = Image.new("RGBA", (fw, fh), bg)
        tile = Image.alpha_composite(tile, f.crop(box))
        sheet.paste(tile, ((i % cols) * fw, (i // cols) * fh))
    sheet.save(os.path.join(prev_dir, "contact_%s.png" % name))


preview()
for g, (frames, lay) in anim0.items():
    contact(g, frames)
if shaft:
    contact("shaft", shaft[0], 8, (0, 0, 0, 255))
print("preview in", prev_dir)
