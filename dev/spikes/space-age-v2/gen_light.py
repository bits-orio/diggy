"""Light sprites for Fulgora skylights (additive blend, premultiplied RGB).
    python3 gen_light.py <graphics/v2/skylight>
sunpool.png  512x512: dappled warm daylight on the floor, soft ragged edge
shaft.png    16 frames of 256x640 in a 4x4 sheet: a slanted shaft of light
             with drifting dust motes, brightest where it meets the floor
"""
import os, sys
import numpy as np
from PIL import Image

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
rng = np.random.default_rng(7)


def value_noise(w, h, cells, seed):
    r = np.random.default_rng(seed).random((cells + 1, cells + 1)).astype(np.float32)
    im = Image.fromarray((r * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255.0


def fbm(w, h, base, octaves, seed):
    acc, amp, tot = np.zeros((h, w), np.float32), 1.0, 0.0
    for o in range(octaves):
        acc += amp * value_noise(w, h, base * 2 ** o, seed + o)
        tot += amp
        amp *= 0.5
    return acc / tot


def save(arr_rgb, path):
    a = np.clip(arr_rgb, 0, 1)
    alpha = np.clip(a.max(axis=2), 0, 1)
    rgba = np.dstack([a, alpha])
    Image.fromarray((rgba * 255).astype(np.uint8), "RGBA").save(path)


# --- sun pool -------------------------------------------------------------
S = 512
y, x = np.mgrid[0:S, 0:S].astype(np.float32)
cx, cy = S / 2, S / 2
# light falls in at an angle: the pool is a slightly long ellipse
d = np.sqrt(((x - cx) / (S * 0.47)) ** 2 + ((y - cy) / (S * 0.41)) ** 2)
edge = fbm(S, S, 5, 4, 11)
d = d + (edge - 0.5) * 0.35
pool = np.clip(1.0 - d, 0, 1) ** 0.9
# dapples: light through a cracked ceiling makes bright patches and shadows
dap = fbm(S, S, 9, 4, 23)
dap = np.clip((dap - 0.38) * 3.2, 0, 1)
streak = fbm(S, S, 3, 3, 31)
inten = pool * (0.6 + 0.6 * dap) * (0.8 + 0.4 * streak)
warm = np.array([1.0, 0.86, 0.6], np.float32)
save(inten[..., None] * warm * 1.25, os.path.join(out, "sunpool.png"))

# --- light shaft with dust motes -------------------------------------------
FW, FH, N = 256, 640, 16
y, x = np.mgrid[0:FH, 0:FW].astype(np.float32)
# the shaft comes down from the upper left, fading in from nothing (the
# ceiling hole is never shown) and widening towards the floor
t = y / FH
centre = FW * 0.32 + t * FW * 0.36
half = FW * (0.16 + 0.30 * t)
across = np.abs(x - centre) / half
rays = fbm(FW, FH, 6, 3, 41)
rays = 0.55 + 0.45 * np.asarray(Image.fromarray((rays * 255).astype(np.uint8)).resize((FW, 8)).resize((FW, FH), Image.BICUBIC), np.float32) / 255
body = np.clip(1 - across, 0, 1) ** 1.6 * np.clip(t * 1.6, 0, 1) ** 1.5 * rays
sheet = np.zeros((FH * 4, FW * 4, 3), np.float32)
motes = rng.random((70, 4)).astype(np.float32)  # x0, y0, phase, size
for f in range(N):
    frame = body[..., None] * warm * 0.85
    ph = f / N
    for m in motes:
        my = ((m[1] + ph + m[2]) % 1.0) * FH
        tt = my / FH
        mc = FW * 0.32 + tt * FW * 0.36
        mx = mc + (m[0] - 0.5) * 2 * FW * (0.16 + 0.30 * tt) * 0.8 + np.sin((ph + m[2]) * 6.283) * 6
        tw = 0.5 + 0.5 * np.sin((ph * 2 + m[3]) * 6.283)
        r = 1.2 + m[3] * 2.2
        g = np.exp(-(((x - mx) ** 2 + (y - my) ** 2) / (2 * r * r)))
        frame += g[..., None] * warm * (0.55 * tw) * np.clip(tt * 2, 0, 1)
    row, col = divmod(f, 4)
    sheet[row * FH:(row + 1) * FH, col * FW:(col + 1) * FW] = frame
save(sheet, os.path.join(out, "shaft.png"))
print("ok", out)

# --- glowing lava cracks: see gen_cracks.py ---------------------------------
