# 05 · RAW 与 DNG

> 目标：拍照时保存**传感器原始 Bayer 数据**，同时保留 JPEG 供相册预览；在电脑端可转成通用 DNG。
> 注意：把 ISP 输出的 NV12 改后缀成 `.raw` 不是 RAW。

## 1. 数据来源

| 项 | 值 | 证据 |
|---|---|---|
| 节点 | `/dev/video11`（`stream_cif_mipi_id0`） | `v4l2-ctl --list-devices` |
| 格式 | `BA10`（Rockchip Compact RAW10，R10C） | `G_FMT` |
| 分辨率 | 2592×1944（5,038,848 像素） | `S_FMT/G_FMT` |
| 位深 | 10 bit | 格式定义 |
| stride | 3328 B | `G_FMT` |
| sizeimage | 6,469,632 B | `G_FMT` |
| 行尾 padding | 88 B/行（3328 − 2592×10/8） | 计算 + 实测 |
| Bayer | GRBG | 四通道均值比对 |
| 黑电平 | 64（工程估计，未标定） | 既往实测 |
| 白电平 | 1023 | 10 bit |

打包方式：**4 像素 / 5 字节，40-bit 小端连续**。不能按普通 `RAW10`（每像素 2 字节）去读。

## 2. 一次拍照的完整路径

```text
1. 预览跑在 video29（NV12 640×480）
2. 拍照：切到 2592×1944，抓 1 帧 ISP 图 → JPEG
3. 停 ISP 流，释放 video29
4. 打开 video11，S_FMT BA10 2592×1944
5. 丢弃前几帧，等 AE/AWB 稳定
6. 按 bytesused 原样写 .raw
7. 读曝光/增益/焦距 → 写 .json
8. 解包 → 16 bit → 黑电平 → 去马赛克 → 白平衡 → 写 .dng
9. 恢复 640×480 预览，重新起流
```

关键：**第 3–8 步全程停 ISP**，所以拍照会明显卡顿；如果 ISP 与 RAW 能同帧输出，体验会好很多，但当前固件的 `/dev/video33`（`rkisp_rawrd2_s`）没有任何格式，走不通。

## 3. 解包

```python
# 简化示意：4 像素 / 5 字节
for i in range(0, len(buf), 5):
    b0, b1, b2, b3, b4 = buf[i:i+5]
    p0 = (b0 << 2) | (b4 & 0x03)
    p1 = (b1 << 2) | ((b4 >> 2) & 0x03)
    p2 = (b2 << 2) | ((b4 >> 4) & 0x03)
    p3 = (b3 << 2) | ((b4 >> 6) & 0x03)
```

必须按 `stride` 逐行处理，**不能假定 `width*10/8`**。

## 4. DNG 封装

`src/raw/dngpack.py` 生成最小可用 DNG：

| 标签 | 值 |
|---|---|
| `ImageWidth` / `ImageLength` | 2592 / 1944 |
| `BitsPerSample` | 16（解包后） |
| `Compression` | 1（未压缩） |
| `PhotometricInterpretation` | 32803（CFA） |
| `CFARepeatPatternDim` | 2, 2 |
| `CFAPattern` | GRBG |
| `BlackLevel` | 64 |
| `WhiteLevel` | 1023 |
| `ColorMatrix1` | XYZ(D50)→linear sRGB 的逆矩阵（**临时值**） |
| `AsShotNeutral` | 由灰世界估计 |

实测：单张 DNG 约 10,078,644 B（2592×1944×2 + 标签），可被 `libraw` / ImageMagick 打开。

> `ColorMatrix1` 没有做色卡标定，颜色只能算"能看"，不能算"准确"。要做准确颜色，需要色卡 + 光源 + 标定流程。

## 5. 文件体积

| 形态 | 体积/张 |
|---|---|
| BA10 紧密打包 | ≈ 6.30 MB |
| 解包 16 bit | ≈ 10.08 MB |
| DNG（16 bit + 标签） | ≈ 10.08 MB |

`/userdisk` 24 GB，`JPEG + RAW + DNG` 三份同时存会很快吃满，建议默认只存 JPEG，RAW 模式再开。

## 6. 验证清单

1. 改变曝光时，RAW 像素值与 `.json` 里的 `exposure/gain` 同步变化；
2. 用四种 Bayer 顺序分别解码，只有 GRBG 不出现迷宫纹/偏色；
3. 灰卡图没有异常色块；
4. 分辨率卡没有明显伪细节；
5. RAW 能拉回 JPEG 已裁掉的高光/暗部；
6. 文件长度、MD5 与重读结果一致；
7. DNG 至少能被两个独立 RAW 软件打开；
8. 连续拍照/空间不足/异常退出不会留下"看起来成功"的残缺文件。

## 7. 现状

- ✅ 真机已生成 `.jpg + .raw + .dng + .json`；
- ✅ DNG 在电脑端可打开；
- 🟡 黑电平、Bayer、颜色矩阵均为工程估计，未标定；
- ❌ 未做同帧 RAW+JPEG 双输出（需要 ISP RAW readback）。

---

下一篇：[06 · 720p60 传感器模式](06-720p60-sensor.md)
