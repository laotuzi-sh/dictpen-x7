import sys
import numpy as np

p = sys.argv[1]
h, stride = 1944, 3328
b = np.fromfile(p, dtype=np.uint8)
if b.size < h * stride:
    print("short file", b.size)
    sys.exit(1)
b = b[:h * stride].reshape(h, stride)[:, :3240].reshape(h, 648, 5).astype(np.uint16)
p0 = ((b[:, :, 1] & 0x03) << 8) | b[:, :, 0]
p1 = ((b[:, :, 2] & 0x0F) << 6) | (b[:, :, 1] >> 2)
p2 = ((b[:, :, 3] & 0x3F) << 4) | (b[:, :, 2] >> 4)
p3 = (b[:, :, 4] << 2) | (b[:, :, 3] >> 6)
img = np.stack([p0, p1, p2, p3], axis=2).reshape(h, 2592)
for name, (y, x) in {"G00": (0, 0), "R01": (0, 1), "B10": (1, 0), "G11": (1, 1)}.items():
    a = img[y::2, x::2].astype(np.float64)
    print("%s mean=%.2f std=%.2f p99=%.1f" % (name, a.mean(), a.std(), np.percentile(a, 99)))
print("range", int(img.min()), int(img.max()))
