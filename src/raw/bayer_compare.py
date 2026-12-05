import numpy as np
from PIL import Image

W, H, STRIDE = 2592, 1944, 3328
PATH = r"<PROJECT_ROOT>\raw\raw1.bin"
OUTDIR = r"<PROJECT_ROOT>\raw"

raw = np.fromfile(PATH, dtype=np.uint8)[:H * STRIDE].reshape(H, STRIDE)
b = raw[:, :W * 5 // 4].reshape(H, W // 4, 5).astype(np.uint16)
p = [(b[:, :, i] << 2) | ((b[:, :, 4] >> sh) & 3) for i, sh in enumerate((6, 4, 2, 0))]
m = np.stack(p, axis=2).reshape(H, W).astype(np.float32)

patterns = {
    "GRBG": (m[0::2, 1::2], (m[0::2, 0::2] + m[1::2, 1::2]) / 2, m[1::2, 0::2]),
    "RGGB": (m[0::2, 0::2], (m[0::2, 1::2] + m[1::2, 0::2]) / 2, m[1::2, 1::2]),
    "BGGR": (m[1::2, 1::2], (m[0::2, 1::2] + m[1::2, 0::2]) / 2, m[0::2, 0::2]),
    "GBRG": (m[1::2, 0::2], (m[0::2, 0::2] + m[1::2, 1::2]) / 2, m[0::2, 1::2]),
}

for name, (R, G, B) in patterns.items():
    rgb = np.stack([R, G, B], axis=2).astype(np.float32)
    means = rgb.reshape(-1, 3).mean(axis=0)
    print(name, "R/G/B mean", [round(float(x), 1) for x in means])
    # 简单灰世界白平衡
    rgb = rgb * (means[1] / np.maximum(means, 1))
    lo, hi = np.percentile(rgb, 1), np.percentile(rgb, 99)
    rgb = np.clip((rgb - lo) / max(hi - lo, 1), 0, 1)
    img = Image.fromarray((rgb ** (1 / 2.2) * 255).astype(np.uint8))
    img.save(f"{OUTDIR}\\bayer_{name}.jpg", quality=90)
    img.resize((648, 486)).save(f"{OUTDIR}\\bayer_{name}_small.jpg", quality=88)
    print("saved", name)
