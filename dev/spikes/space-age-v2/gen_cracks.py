"""Glowing lava cracks, one tile, additive: Voronoi cell edges (second-nearest
minus nearest distance), tileable.  python3 gen_cracks.py <out.png>"""
import sys
import numpy as np
from PIL import Image
C = 128
rng = np.random.default_rng(99)
y, x = np.mgrid[0:C, 0:C].astype(np.float32)
pts = []
while len(pts) < 12:
    p = rng.random(2) * C
    if all(min(abs(p[0] - q[0]), C - abs(p[0] - q[0])) ** 2 + min(abs(p[1] - q[1]), C - abs(p[1] - q[1])) ** 2 > 28 ** 2 for q in pts):
        pts.append(p)
ds = []
for px, py in pts:
    best = np.full((C, C), 1e9, np.float32)
    for ox in (-C, 0, C):
        for oy in (-C, 0, C):
            best = np.minimum(best, np.sqrt((x - px - ox) ** 2 + (y - py - oy) ** 2))
    ds.append(best)
ds = np.sort(np.stack(ds), axis=0)
edge = np.clip(1 - (ds[1] - ds[0]) / 6.0, 0, 1) ** 2.2
def vn(cells, seed):
    r = np.random.default_rng(seed).random((cells + 1, cells + 1)).astype(np.float32)
    return np.asarray(Image.fromarray((r * 255).astype(np.uint8)).resize((C, C), Image.BICUBIC), np.float32) / 255
edge *= 0.5 + 0.8 * (vn(4, 57) + 0.5 * vn(8, 58)) / 1.5
img = edge[..., None] * np.array([1.0, 0.42, 0.08]) + (edge ** 4)[..., None] * np.array([1.0, 0.85, 0.4]) * 0.8
img = np.clip(img, 0, 1)
Image.fromarray((np.dstack([img, img.max(axis=2)]) * 255).astype(np.uint8), "RGBA").save(sys.argv[1])
