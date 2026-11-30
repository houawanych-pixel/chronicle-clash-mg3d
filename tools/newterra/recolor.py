"""recolor.py RAW OUT: New Terra's colours for Chronicle Clash. Homelancer paints its city and foundry tiles in
concrete greys; Chronicle Clash is medieval, so grey ground (low colour, not the bright ice) becomes meadow green,
blended softly so tile borders stay smooth."""
import sys
import numpy as np
from PIL import Image, ImageFilter
im = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(np.float32) / 255.0
mx = im.max(2); mn = im.min(2)
sat = (mx - mn) / np.maximum(mx, 1e-3)
grey = np.clip((0.34 - sat) / 0.14, 0, 1) * np.clip((0.78 - mx) / 0.12, 0, 1)
g = Image.fromarray((grey * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6))
grey = np.asarray(g).astype(np.float32)[..., None] / 255.0
h, w = mx.shape
yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
v = 0.5 + 0.5 * np.sin(xx * 0.05 + np.sin(yy * 0.04) * 2.0) * np.sin(yy * 0.037)
meadow = np.stack([0.30 + 0.08 * v, 0.47 + 0.07 * v, 0.20 + 0.04 * v], -1)
lum = im.mean(2, keepdims=True)
meadow = meadow * (0.85 + 0.3 * (lum - lum.mean()))
out = im * (1 - grey) + meadow * grey
Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(sys.argv[2])
print('grey share', float(grey.mean()))
