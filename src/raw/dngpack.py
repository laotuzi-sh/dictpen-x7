#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把词典笔的 .raw (BA10, 2592x1944, stride 3328) + .json 封装为未压缩 DNG。

用法:
    py -3 dngpack.py IMG_xxx.raw [IMG_xxx.json] [out.dng]

说明:
- 像素解包为 16-bit, 保留 10-bit 原始值 (0..1023), 不做去马赛克。
- BlackLevel/WhiteLevel 来自 JSON, 目前是未标定的估计值。
- ColorMatrix1 使用 sRGB 原色的临时矩阵, 未做色卡标定, 颜色不保证准确。
- AsShotNeutral 由图像灰度世界估算, 仅用于让 DNG 打开时不至于严重偏色。
"""
import json
import os
import struct
import sys

import numpy as np
from PIL import Image

SRGB2XYZ = np.array([
    [0.4360747, 0.3850649, 0.1430804],
    [0.2225045, 0.7168786, 0.0606169],
    [0.0139322, 0.0971045, 0.7141733],
], dtype=np.float64)
IDENTITY = [(1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)]
# DNG ColorMatrix1 的定义是 XYZ -> 相机原生空间; 假设相机原生≈sRGB 时用该矩阵
XYZ2SRGB = [
    (3.1338564, -1.6168668, -0.4906148),
    (-0.9787686, 1.9161415, 0.0334541),
    (0.0719452, -0.2289913, 1.4052427),
]

W_DEF, H_DEF, STRIDE_DEF = 2592, 1944, 3328
BLACK_DEF, WHITE_DEF = 64, 1023

TIFF_BYTE, TIFF_ASCII, TIFF_SHORT, TIFF_LONG = 1, 2, 3, 4
TIFF_RATIONAL, TIFF_UNDEFINED, TIFF_SLONG, TIFF_SRATIONAL = 5, 7, 9, 10
TYPE_SIZE = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 7: 1, 9: 4, 10: 8}


def unpack_ba10(raw, w, h, stride):
    """Rockchip compact RAW10: 4 像素连续 40-bit 小端打包, 每 4 像素占 5 字节。

    p0 = (b1 & 0x03) << 8 | b0
    p1 = (b2 & 0x0F) << 6 | (b1 >> 2)
    p2 = (b3 & 0x3F) << 4 | (b2 >> 4)
    p3 = (b4 << 2) | (b3 >> 6)
    """
    need = stride * h
    if len(raw) < need:
        raise ValueError(f"RAW 长度不足: {len(raw)} < {need}")
    rows = np.frombuffer(raw, dtype=np.uint8, count=need).reshape(h, stride)
    active = rows[:, : w * 5 // 4]
    b = active.reshape(h, w // 4, 5).astype(np.uint16)
    p0 = ((b[:, :, 1] & 0x03) << 8) | b[:, :, 0]
    p1 = ((b[:, :, 2] & 0x0F) << 6) | (b[:, :, 1] >> 2)
    p2 = ((b[:, :, 3] & 0x3F) << 4) | (b[:, :, 2] >> 4)
    p3 = (b[:, :, 4] << 2) | (b[:, :, 3] >> 6)
    return np.stack([p0, p1, p2, p3], axis=2).reshape(h, w)


def gray_world_neutral(img, black, white):
    """按 Bayer 通道统计, 估算 AsShotNeutral; 排除饱和/黑电平像素。"""
    even_r = np.arange(img.shape[0]) % 2 == 0
    even_c = np.arange(img.shape[1]) % 2 == 0
    e, c = even_r[:, None], even_c[None, :]
    # GRBG: (even,even)=G, (even,odd)=R, (odd,even)=B, (odd,odd)=G
    masks = {
        "R": e & ~c,
        "G": (e & c) | (~e & ~c),
        "B": ~e & c,
    }
    means = {}
    valid = (img > black) & (img < white - 4)
    for k, m in masks.items():
        mm = img[m & valid]
        means[k] = float(mm.mean()) if mm.size else 1.0
    g = means["G"] if means["G"] > 0 else 1.0
    return tuple(max(means[k] / g, 1e-4) for k in ("R", "G", "B")), means


def rational_pairs(values, den=10000):
    out = []
    for v in values:
        n = int(round(float(v) * den))
        if n < 0:
            out.append((0, 1))
        else:
            out.append((n, den))
    return out


def fit_matrix(img, jpg_path, black, white, neutral):
    """用同次 ISP JPEG 作为参考, 拟合相机 RGB -> XYZ(D50) 的临时 3x3 矩阵。

    不是色卡标定, 只用于让未标定的 DNG 在本机上颜色接近相机直出。
    """
    h, w = img.shape
    t = img.reshape(h // 2, 2, w // 2, 2).astype(np.float32)
    G = (t[:, 0, :, 0] + t[:, 1, :, 1]) / 2.0
    R = t[:, 0, :, 1]
    B = t[:, 1, :, 0]
    wb = (1.0 / neutral[0], 1.0, 1.0 / neutral[2])
    cam = np.stack([
        np.clip((R - black) * wb[0], 0, white - black),
        np.clip((G - black) * wb[1], 0, white - black),
        np.clip((B - black) * wb[2], 0, white - black),
    ], axis=2)
    jpg = Image.open(jpg_path).convert("RGB").resize((w // 2, h // 2), Image.BOX)
    srgb = np.asarray(jpg, dtype=np.float32) / 255.0
    lin = np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)
    xyz = lin.reshape(-1, 3) @ SRGB2XYZ.T
    xyz = xyz.reshape(h // 2, w // 2, 3)
    lum = xyz[:, :, 1]
    mask = (cam.max(axis=2) < white - black - 8) & (cam.min(axis=2) > 5)
    mask &= (lum > 0.02) & (lum < 0.9)
    X = cam[mask][::2]
    Y = xyz[mask][::2]
    if len(X) < 1000:
        raise ValueError(f"可用于拟合的像素太少: {len(X)}")
    M, _, _, _ = np.linalg.lstsq(X, Y, rcond=None)
    cm = [tuple(float(v) for v in row) for row in M.T]
    resid = float(np.sqrt(np.mean((X @ M - Y) ** 2)))
    print(f"  fit_matrix: {len(X)} px, rms_xyz={resid:.5f}")
    return cm, resid


def write_dng(out_path, img, meta, black, white, neutral, means, cfa="GRBG", matrix="srgb", cm_fit=None):
    CFA = {
        "RGGB": [0, 1, 1, 2],
        "GRBG": [1, 0, 2, 1],
        "GBRG": [1, 2, 0, 1],
        "BGGR": [2, 1, 1, 0],
    }
    if cfa not in CFA:
        raise ValueError(f"未知 CFA: {cfa}")
    h, w = img.shape
    desc = (
        "DictPen X7 gc05a2 RAW, uncalibrated. "
        f"BlackLevel={black} (estimate), WhiteLevel={white}. "
        "AsShotNeutral=gray-world estimate. ColorMatrix1=XYZ->sRGB (provisional, uncalibrated). "
        f"Exposure={meta.get('exposure')} AnalogueGain={meta.get('analogue_gain')} "
        "(driver units, uncalibrated). "
        "RAW and JPEG captured sequentially, not the same frame."
    )
    unique_model = "DictPen X7 gc05a2"
    dt = str(meta.get("capture_time", "")).replace("-", ":", 2)
    if "." in dt:
        dt = dt.split(".")[0]

    # DNG ColorMatrix1 = XYZ(D50) -> 相机原生空间; 未标定时假设相机原生≈sRGB
    cm = XYZ2SRGB
    if matrix == "identity":
        cm = IDENTITY
    elif matrix == "srgb_t":
        cm = [
            (0.4360747, 0.2225045, 0.0139322),
            (0.3850649, 0.7168786, 0.0971045),
            (0.1430804, 0.0606169, 0.7141733),
        ]
    elif matrix == "fit" and cm_fit is not None:
        cm = cm_fit
    cm_flat = [v for row in cm for v in row]
    cm_payload = b"".join(struct.pack("<ii", int(round(v * 1000000)), 1000000) for v in cm_flat)
    neutral_payload = b"".join(struct.pack("<II", n, d) for n, d in rational_pairs(neutral))

    entries = [
        (254, TIFF_LONG, 1, struct.pack("<I", 0)),
        (256, TIFF_LONG, 1, struct.pack("<I", w)),
        (257, TIFF_LONG, 1, struct.pack("<I", h)),
        (258, TIFF_SHORT, 1, struct.pack("<H", 16)),
        (259, TIFF_SHORT, 1, struct.pack("<H", 1)),
        (262, TIFF_SHORT, 1, struct.pack("<H", 32803)),
        (270, TIFF_ASCII, len(desc) + 1, desc.encode("ascii", "replace") + b"\x00"),
        (271, TIFF_ASCII, 8, b"DictPen\x00"),
        (272, TIFF_ASCII, 11, b"DictPen X7\x00"),
        (273, TIFF_LONG, 1, struct.pack("<I", 0)),  # 占位, 稍后回填
        (274, TIFF_SHORT, 1, struct.pack("<H", 1)),
        (277, TIFF_SHORT, 1, struct.pack("<H", 1)),
        (278, TIFF_LONG, 1, struct.pack("<I", h)),
        (279, TIFF_LONG, 1, struct.pack("<I", w * h * 2)),
        (282, TIFF_RATIONAL, 1, struct.pack("<II", 72, 1)),
        (283, TIFF_RATIONAL, 1, struct.pack("<II", 72, 1)),
        (284, TIFF_SHORT, 1, struct.pack("<H", 1)),
        (296, TIFF_SHORT, 1, struct.pack("<H", 2)),
        (305, TIFF_ASCII, 20, b"DictPen raw2dng 1.0\x00"),
        (306, TIFF_ASCII, len(dt) + 1, dt.encode("ascii", "replace") + b"\x00"),
        (33421, TIFF_SHORT, 2, struct.pack("<HH", 2, 2)),
        (33422, TIFF_BYTE, 4, bytes(CFA[cfa])),
        (50706, TIFF_BYTE, 4, bytes([1, 1, 0, 0])),
        (50707, TIFF_BYTE, 4, bytes([1, 0, 0, 0])),
        (50708, TIFF_ASCII, len(unique_model) + 1, unique_model.encode("ascii") + b"\x00"),
        (50710, TIFF_BYTE, 3, bytes([0, 1, 2])),
        (50711, TIFF_SHORT, 1, struct.pack("<H", 1)),
        (50713, TIFF_SHORT, 2, struct.pack("<HH", 1, 1)),
        (50714, TIFF_SHORT, 1, struct.pack("<H", int(black))),
        (50717, TIFF_SHORT, 1, struct.pack("<H", int(white))),
        (50719, TIFF_SHORT, 2, struct.pack("<HH", 0, 0)),
        (50720, TIFF_LONG, 2, struct.pack("<II", w, h)),
        (50728, TIFF_RATIONAL, 3, neutral_payload),
        (50829, TIFF_LONG, 4, struct.pack("<IIII", 0, 0, h, w)),
    ]
    if matrix != "none":
        entries.append((50721, TIFF_SRATIONAL, 9, cm_payload))
        entries.append((50778, TIFF_SHORT, 1, struct.pack("<H", 21)))  # D65, 临时
    entries.sort(key=lambda e: e[0])

    pixel = np.ascontiguousarray(img, dtype="<u2").tobytes()
    n = len(entries)
    ifd_size = 2 + 12 * n + 4
    extra = bytearray()
    data_off = 8 + ifd_size
    parts = []
    for tag, typ, count, payload in entries:
        size = TYPE_SIZE[typ] * count
        if size <= 4:
            parts.append((tag, typ, count, payload + b"\x00" * (4 - size)))
        else:
            if len(extra) % 2:
                extra += b"\x00"
            off = data_off + len(extra)
            parts.append((tag, typ, count, struct.pack("<I", off)))
            extra += payload
    if len(extra) % 2:
        extra += b"\x00"
    pixel_off = data_off + len(extra)
    if pixel_off % 4:
        pad = 4 - (pixel_off % 4)
        extra += b"\x00" * pad
        pixel_off += pad
    # 回填 StripOffsets
    parts = [
        (tag, typ, count, struct.pack("<I", pixel_off) if tag == 273 else val)
        for tag, typ, count, val in parts
    ]

    header = b"II" + struct.pack("<HI", 42, 8)
    ifd = bytearray(struct.pack("<H", n))
    for tag, typ, count, val in parts:
        ifd += struct.pack("<HHI", tag, typ, count) + val
    ifd += struct.pack("<I", 0)

    with open(out_path, "wb") as f:
        f.write(header)
        f.write(ifd)
        f.write(extra)
        f.write(pixel)
    return {
        "path": out_path,
        "size": os.path.getsize(out_path),
        "width": w,
        "height": h,
        "pixel_offset": pixel_off,
        "neutral": neutral,
        "means": means,
    }


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    raw_path = sys.argv[1]
    argv = sys.argv[2:]
    cfa = "GRBG"
    matrix = "xyz2srgb"
    ref_path = None
    pos = []
    i = 0
    while i < len(argv):
        if argv[i] == "--cfa" and i + 1 < len(argv):
            cfa = argv[i + 1]
            i += 2
        elif argv[i] == "--matrix" and i + 1 < len(argv):
            matrix = argv[i + 1]
            i += 2
        elif argv[i] == "--ref" and i + 1 < len(argv):
            ref_path = argv[i + 1]
            i += 2
        else:
            pos.append(argv[i])
            i += 1
    base = os.path.splitext(raw_path)[0]
    json_path = pos[0] if len(pos) > 0 else base + ".json"
    out_path = pos[1] if len(pos) > 1 else base + ".dng"

    meta = {}
    if os.path.exists(json_path):
        with open(json_path, "r", encoding="utf-8") as f:
            meta = json.load(f)
    w = int(meta.get("width", W_DEF))
    h = int(meta.get("height", H_DEF))
    stride = int(meta.get("stride", STRIDE_DEF))
    black = int(meta.get("black_level", BLACK_DEF))
    white = int(meta.get("white_level", WHITE_DEF))
    if meta.get("bayer", "GRBG") != "GRBG":
        print(f"警告: JSON Bayer={meta.get('bayer')}, 本工具默认按 GRBG 解包")

    with open(raw_path, "rb") as f:
        raw = f.read()
    img = unpack_ba10(raw, w, h, stride)
    neutral, means = gray_world_neutral(img, black, white)
    cm_fit = None
    if matrix == "fit":
        ref = ref_path or (base + ".jpg")
        if not os.path.exists(ref):
            raise SystemExit(f"缺少参考 JPEG: {ref} (用 --ref 指定)")
        cm_fit, _ = fit_matrix(img, ref, black, white, neutral)
    info = write_dng(out_path, img, meta, black, white, neutral, means, cfa, matrix, cm_fit)
    print(f"DNG ok {out_path}")
    print(f"  {w}x{h} pixels={w * h} size={info['size']} bytes offset={info['pixel_offset']}")
    print(f"  black={black} white={white} bayer={cfa} matrix={matrix}")
    print(f"  channel means R/G/B = {means['R']:.1f}/{means['G']:.1f}/{means['B']:.1f}")
    print(f"  AsShotNeutral = {neutral[0]:.4f},{neutral[1]:.4f},{neutral[2]:.4f} (gray-world estimate)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
