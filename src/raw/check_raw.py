import sys
import numpy as np
from PIL import Image

W, H, STRIDE = 2592, 1944, 3328
PATH = sys.argv[1] if len(sys.argv) > 1 else r"<PROJECT_ROOT>\raw\raw1.bin"
OUT = sys.argv[2] if len(sys.argv) > 2 else r"<PROJECT_ROOT>\raw\raw1_preview.jpg"

raw = np.fromfile(PATH, dtype=np.uint8)
print("file_bytes", raw.size, "expect", H * STRIDE)

rows = raw[:H * STRIDE].reshape(H, STRIDE)
active = rows[:, :W * 5 // 4]
pad = rows[:, W * 5 // 4:]

b = active.reshape(H, W // 4, 5).astype(np.uint16)
# Rockchip compact RAW10: 40-bit little-endian continuous packing
p0 = ((b[:, :, 1] & 0x03) << 8) | b[:, :, 0]
p1 = ((b[:, :, 2] & 0x0F) << 6) | (b[:, :, 1] >> 2)
p2 = ((b[:, :, 3] & 0x3F) << 4) | (b[:, :, 2] >> 4)
p3 = (b[:, :, 4] << 2) | (b[:, :, 3] >> 6)
m = np.stack([p0, p1, p2, p3], axis=2).reshape(H, W)

pct = np.percentile(m, [0, 0.1, 1, 50, 99, 99.9, 100])
print("min/p0.1/p1/p50/p99/p99.9/max", [int(x) for x in pct])
print("mean", round(float(m.mean()), 2))
print("pad_min_max_mean", int(pad.min()), int(pad.max()), round(float(pad.mean()), 2))
print("pad_nonzero", int(np.count_nonzero(pad)))

def gstats(name, gmask, rmask, bmask):
    gm = m[gmask].mean()
    print(name, "G", round(float(gm), 2), "R", round(float(m[rmask].mean()), 2),
          "B", round(float(m[bmask].mean()), 2))

# 四种 Bayer 排列的通道均值，用于判断哪种最自洽
even_r, even_c = np.arange(H) % 2 == 0, np.arange(W) % 2 == 0
E, C = even_r[:, None], even_c[None, :]
print("--- bayer candidates ---")
gstats("GRBG", (E & C) | (~E & ~C), E & ~C, ~E & C)
gstats("RGGB", (E & ~C) | (~E & C), E & C, ~E & ~C)
gstats("BGGR", (E & ~C) | (~E & C), ~E & ~C, E & C)
gstats("GBRG", (E & C) | (~E & ~C), ~E & C, E & ~C)

# 按 GRBG 半分辨率输出预览
R = np.zeros_like(m); G = np.zeros_like(m); B = np.zeros_like(m)
R[E & ~C] = m[E & ~C]
G[(E & C) | (~E & ~C)] = m[(E & C) | (~E & ~C)]
B[~E & C] = m[~E & C]
rgb = np.stack([R, G, B], axis=2).astype(np.float32)
rgb = rgb.reshape(H // 2, 2, W // 2, 2, 3).mean(axis=(1, 3))
lo, hi = np.percentile(rgb, 1), np.percentile(rgb, 99)
rgb = np.clip((rgb - lo) / max(hi - lo, 1), 0, 1)
Image.fromarray((rgb ** (1 / 2.2) * 255).astype(np.uint8)).save(OUT, quality=90)
print("saved", OUT)
