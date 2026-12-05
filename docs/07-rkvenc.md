# 07 · 恢复 RK3562 硬件编码器（RKVENC）

> 初始结论是"这版固件没有硬件编码器"。后来证明：**硬件在，驱动代码在，只是设备树没把节点打开**。
> 状态：内核已成功 probe，用户态 MPP 编码路径已接入，**完整链路帧率待系统实测**。

## 1. 初始证据（为什么一开始判定不可行）

| 检查 | 结果 |
|---|---|
| `/dev/rkvenc` | 不存在 |
| `/proc/devices` | 只有 `245 mpp_service`，无独立 venc 字符设备 |
| `/proc/mpp_service/supports-device` | 只有 `RKVDEC`、`RKJPEGD` |
| `mpp_init(ENC, AVC)` | `-1` |
| dmesg | 只 probe 了 `mpp_jpgdec`、`mpp_rkvdec2` |
| 现存 H.264 样本 | 640×480 / Constrained Baseline / Level 3.0 |

这些证据只能证明"用户态拿不到编码器"，**不能证明 SoC 没有编码单元**。RK3562 官方规格明确支持 1080p60 H.264 编码，设备里的 MPP 库也带 VEPU540C 相关代码。

## 2. 缺口定位

结论：**驱动代码在 SDK 里，但 `rk3562_linux_dictpen_defconfig` 没开 `ROCKCHIP_MPP_RKVENC2`，设备树也没有 `rkvenc` 节点。**

于是分两步：

1. 设备树加 `rkvenc@ff360000` + `iommu@ff36f000`；
2. 用原厂 defconfig 重编 `rk_vcodec.ko`，打开 RKVENC2。

## 3. 设备树

参考同平台 DTS 的节点结构，在 `dtb_venc.dts` 中补出：

```dts
rkvenc: rkvenc@<base> {
    compatible = "rockchip,rk3562-rkvenc", "rockchip,rkvenc";
    reg = <...>;                       /* 以 dtb_orig.dts 的地址为准 */
    interrupts = <...>;                /* 以原厂 DTS 中断号为准 */
    clocks = <...>;                    /* aclk / hclk / core */
    clock-names = "aclk", "hclk", "core";
    power-domains = <...>;             /* VENC 电源域 */
    iommus = <&venc_iommu>;
    status = "okay";
};

venc_iommu: iommu@<base> {
    compatible = "rockchip,iommu-v2";
    reg = <...>;
    interrupts = <...>;
    clocks = <...>;
    clock-names = "aclk", "iface";
    power-domains = <...>;
    #iommu-cells = <0>;
    status = "okay";
};
```

> 这里**故意不写具体地址/中断/时钟**：它们必须从你设备的原厂 DTS/DTB 中取，不能照抄。
> 实际改动见 `src/boot/dtb_venc.dts` 与 `dtb_orig.dts` 的 diff；`check_dtb.py` / `dis_mpp.py` 可用来核对节点与驱动绑定。

完整改动见 `src/boot/dtb_venc.dts`（与 `dtb_orig.dts` 的 diff）。

## 4. 重编 `rk_vcodec.ko`

`src/boot/build_venc_dictpen.sh` 的要点：

```sh
make ARCH=arm64 rk3562_linux_dictpen_defconfig
scripts/config --module  ROCKCHIP_MPP_SERVICE
scripts/config --enable  ROCKCHIP_MPP_RKVDEC2
scripts/config --enable  ROCKCHIP_MPP_VDPU2
scripts/config --enable  ROCKCHIP_MPP_JPGDEC
scripts/config --enable  ROCKCHIP_MPP_RKVENC2   # ← 关键
scripts/config --disable MODULE_SIG
scripts/config --disable MODVERSIONS
make modules_prepare
make M=drivers/video/rockchip/mpp rk_vcodec.ko
```

必须在**与设备内核同版本、同配置**的源码树里编，否则 `vermagic` 不匹配，`insmod` 会失败。

## 5. 加载

`src/boot/load_venc.sh`：

```sh
[ -d /proc/device-tree/rkvenc@ff360000 ] || exit 0
lsmod | grep -q rk_vcodec && rmmod rk_vcodec
insmod /userdisk/gc05a2build/rk_vcodec_dictpen.ko
# 绑定检查
ls /sys/bus/platform/drivers/mpp_rkvenc2/ff360000.rkvenc
```

失败回滚：

```sh
rmmod rk_vcodec
insmod /system/lib/modules/rk_vcodec.ko
```

注意：`rk_vcodec.ko` 同时管解码和编码，替换后**解码也要回归测试**。

## 6. 实测日志

设备重启后 dmesg 出现：

```text
mpp_rkvenc2 ff360000.rkvenc: Adding to iommu group 2
mpp_rkvenc2 ff360000.rkvenc: probing start
mpp_rkvenc2 ff360000.rkvenc: dev_pm_opp_set_regulators: no regulator (venc) found: -19
mpp_rkvenc2 ff360000.rkvenc: probing finish
```

解读：

- `probing finish` 说明**设备已注册、驱动已绑定**，这是关键进展；
- `no regulator (venc)` 表示 OPP 没找到调压器，**可能是非致命警告**（编码器仍可用），但会影响频率/功耗策略，需要实测确认；
- 还没有"编码一帧成功"的端到端日志，所以状态是 🟡 而不是 ✅。

## 7. 用户态接入

`camera.cpp` 增加了 `HAVE_MPP` 分支：

```cpp
#ifdef HAVE_MPP
#include "rk_mpi.h"
...
static MppCtx g_mpp;
static MppApi *g_mpp_mpi;
static MppEncCfg g_mpp_cfg;
```

流程：NV12 → `mpp_frame` → `encode_put_frame` → `encode_get_packet` → 写 `.h264` → `ffmpeg` 封装。

注意：

- MPP 编码器对宽高有对齐要求（通常 16 对齐），720p / 1080p 都满足；
- 送入格式最好是 NV12，避免 CPU 再做一次 I420 转换；
- 必须用 DMA-BUF / 物理连续 buffer，否则会多一次拷贝；
- 如果 `mpp_init(ENC)` 仍返回 `-1`，先查 `/proc/mpp_service/supports-device` 是否出现 RKVENC。

## 8. 目标与验收

| 目标 | 可行性 |
|---|---|
| 720p60 H.264（硬编） | 高：编码器支持 1080p60，sensor 720p60 模式已修 |
| 1080p30 H.264 | 高：编码器上限内，需 5MP 裁剪/缩放 |
| 1440×1080@30（4:3） | 待验证编码器尺寸约束 |
| 2592×1944@30 硬编 | 不可行：超出编码器上限，需先缩放 |
| 2592×1944@60 | 不可行：sensor 全尺寸只有 30 fps |

完整矩阵见 [08](08-hd-video-feasibility.md)。

## 9. 风险

- 替换 `rk_vcodec.ko` 影响整个 MPP 栈，**解码回归必须测**；
- DTB 改错可能无法开机，必须只动非活动槽并保留原 boot；
- `no regulator` 可能导致编码器频率上不去，需实测帧率与温度；
- 内核模块签名/版本不匹配会直接 `insmod` 失败，不要强行加载。

---

下一篇：[08 · 高清录像可行性](08-hd-video-feasibility.md)
