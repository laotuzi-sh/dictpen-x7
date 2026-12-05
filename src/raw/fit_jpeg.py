"""用设备自己的 JPEG 作为参考, 拟合 RAW(相机RGB) -> 线性 sRGB 的 3x3 矩阵.

用途: 没有标准色卡时的临时方案. 输出 ColorMatrix1 / AsShotNeutral 建议值,
并报告拟合残差. 该矩阵是"观感拟合", 不是比色标定.

用法: py -3 fit_jpeg.py shot.raw shot.jpg
"""
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, r"<PROJECT_ROOT>\raw")
from dngpack import unpack_ba10

W, H, STRIDE = 2592, 1944, 3328
BLACK = 64.0

XYZ2SRGB = np.array([
    [3.2404542, -1.5371385, -0.4985314],
    [-0.9692660, 1.8760108, 0.0415560],
    [0.0556434, -0.2040259, 1.0572252],
])


def srgb_to_linear(x):
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)


def linear_to_lab(x):
    xyz = x @ np.array([
        [0.4124564, 0.3575761, 0.1804375],
        [0.2126729, 0.7151522, 0.0721750],
        [0.0193339, 0.1191920, 0.9503041],
    ]).T
    t = xyz / np.array([0.95047, 1.0, 1.08883])
    f = np.where(t > 0.008856, np.cbrt(t), 7.787 * t + 16.0 / 116.0)
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], 1)


def main(raw_path, jpg_path):
    raw = open(raw_path, "rb").read()
    img = np.clip(unpack_ba10(raw, W, H, STRIDE).astype(np.float32) - BLACK, 0, None)
    R = img[0::2, 1::2]
    G = 0.5 * (img[0::2, 0::2] + img[1::2, 1::2])
    B = img[1::2, 0::2]
    cam = np.stack([R.ravel(), G.ravel(), B.ravel()], 1)

    jp = np.asarray(Image.open(jpg_path).convert("RGB").resize(
        (R.shape[1], R.shape[0]), Image.BILINEAR), dtype=np.float32) / 255.0
    srgb = srgb_to_linear(jp).reshape(-1, 3)

    mx = srgb.max(1)
    mask = (mx < 0.90) & (mx > 0.04) & (cam.min(1) > 10) & (cam.max(1) < 1000)
    A, Y = cam[mask], srgb[mask]

    scale = A.mean(0)
    M2, *_ = np.linalg.lstsq(A / scale, Y, rcond=None)
    M = M2 / scale[:, None]          # cam -> linear sRGB

    pred = A @ M.T
    lab1, lab2 = linear_to_lab(np.clip(pred, 0, 1)), linear_to_lab(np.clip(Y, 0, 1))
    dE = np.sqrt(((lab1 - lab2) ** 2).sum(1))

    CM = np.linalg.inv(M) @ XYZ2SRGB  # XYZ -> camera
    neutral = np.linalg.inv(M) @ np.array([1.0, 1.0, 1.0])
    neutral = neutral / neutral[1]

    print("pixels", len(A))
    print("M cam->lin_sRGB\n", np.array2string(M, precision=5, suppress_small=True))
    print("dE76 mean/median/p95/max", np.round(
        [dE.mean(), np.median(dE), np.percentile(dE, 95), dE.max()], 2))
    print("ColorMatrix1 (XYZ->cam)\n", np.array2string(CM, precision=7, suppress_small=True))
    print("AsShotNeutral", np.round(neutral, 4))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
