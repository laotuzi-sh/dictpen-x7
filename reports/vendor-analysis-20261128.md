# 有道词典笔 X7 相机链路 vendor 分析报告

- 设备：Youdao DictionaryPen（RK3562 平台，型号 YDPX7-1）
- 分析时间：2026-11-28
- 分析方式：SSH 真机（<DEVICE_IP>:2222）+ v4l2-ctl + /proc + dmesg + gdb core 回溯 + 既往压测数据
- 结论标注规则：**[实测]** = 本次命令/文件直接得到；**[既往实测]** = 本机此前压测记录；**[推测]** = 有线索但未证实

---

## 1. 系统与硬件基线

| 项目 | 值 | 依据 |
|---|---|---|
| SoC | Rockchip RK3562（`rockchip,rk3562-orange-v10`） | [实测] `/proc/device-tree/compatible` |
| 内核 | Linux 5.10.160 #5 SMP，构建于 2025-11-03 | [实测] `uname -a` |
| 内存 | 1,016,288 kB（约 1GB） | [实测] `/proc/meminfo` |
| CMA | CmaTotal 131,072 kB；流式采集时 CmaFree 可降到 0，空闲时可回升到约 70 MB | [实测] 多次读取 `/proc/meminfo` |
| 存储 | /userdisk 24G，已用 5.8G，可用 17G | [实测] `df -h /userdisk` |
| CPU 调频 | policy0 为 `userspace`，当前 408 MHz | [实测] sysfs |
| 摄像头传感器 | GalaxyCore GC05A2，5MP，2 lane，pixel_rate 180.4 MHz | [实测] dmesg `gc05a2 2-0037` |
| 对焦马达 | DW9714 | [实测] dmesg |
| ISP | rkisp（ISP clk 297 MHz） | [实测] dmesg |
| MPP | 仅 RKVDEC + RKJPEGD，无编码器 | [实测] `/proc/mpp_service/supports-device` |

---

## 2. 摄像头链路与节点能力

### 2.1 链路

```
GC05A2 (I2C 2-0037, CSI2 2-lane)
  → rockchip-csi2-dphy3
  → rkcif-mipi-lvds2
      ├─ /dev/video11  stream_cif_mipi_id0   RAW Bayer（BA10）
      └─ rkisp-vir1 → /dev/video29  rkisp_mainpath  NV12/UYVY 等
```

- [实测] `/dev/video11` 名称 `stream_cif_mipi_id0`；支持 RG10/BA10/GB10/BG10/Y10，尺寸 64×64–2592×1944，步进 8。
- [实测] `/dev/video29` 名称 `rkisp_mainpath`；支持 UYVY/NV16/NV61/NV21/NV12/NM21/NM12。
- [实测] `/dev/video33` 名称 `rkisp_rawrd2_s`，`--list-formats-ext` 返回空，**当前固件没有暴露可用的 ISP RAW readback 格式**。

### 2.2 RAW 关键参数（已用于 DNG 封装）

| 参数 | 值 | 依据 |
|---|---|---|
| 分辨率 | 2592×1944（5,038,848 像素） | [实测] S_FMT/G_FMT |
| 位深 | 10 bit | [实测] BA10 |
| stride | 3328 字节 | [实测] |
| sizeimage | 6,469,632 字节 | [实测] |
| 行尾填充 | 每行 88 字节 padding | [实测] 6,469,632 = 1944×3328；3328−2592×10/8 = 88 |
| 打包 | Rockchip Compact RAW10（R10C），4 像素/5 字节，40-bit 小端连续 | [实测] vendor `pixel_layer_convert` 逻辑 + 解包验证 |
| Bayer | GRBG | [实测] (0,0)/(1,1) 通道均值接近，(0,1)/(1,0) 差异 17–70 |
| 黑电平 | 64（未标定） | [既往实测] 估计值 |
| 白电平 | 1023 | [实测] 10-bit |

DNG 已在电脑端验证可被 libraw / ImageMagick 打开；ColorMatrix1 使用 XYZ(D50)→linear sRGB 的逆矩阵作为临时矩阵，属于**未标定近似**，不是厂商校准数据。

---

## 3. 视频编解码能力

### 3.1 硬编不可用（结论明确）

- [实测] `/proc/mpp_service/supports-device` 只有：
  - `DEVICE[9]: RKVDEC HW_ID:0x72bb0f01`
  - `DEVICE[13]: RKJPEGD HW_ID:0xdb1f0005`
- [实测] `/dev` 下没有 `rkvenc` 节点。
- [既往实测] `mpp_probe`：`mpp_init(ENC, AVC) = -1`，`mpp_init(DEC) = 0`。
- [实测] 内核 dmesg 中 `mpp_service` 只 probe 了 `mpp_jpgdec` 与 `mpp_rkvdec2`，没有编码器设备。

**结论：这版固件/内核没有向用户态暴露硬件 H.264 编码器，MPP 硬编路线不可行。**（依据：设备节点 + MPP 能力表 + probe 返回值，三者一致）

### 3.2 软编性能（既往实测）

| 分辨率 | 线程 | 实测帧率 |
|---|---|---|
| 1920×1440 | 4 | 3.23 fps |
| 1280×960 | 4 | 3.31 fps |
| 640×480 | 4 | 14.14 fps |

叠加因素：CPU governor 为 `userspace` 且固定在 408 MHz；即使手动改频率也未恢复（既往记录），说明还存在其他瓶颈或策略限制。640×480@30 的 sensor 输出本身不是瓶颈（dmesg pixel_rate 180.4 MHz，既往录像可到 29–30 fps）。

---

## 4. 发现的问题与 Bug 清单

| # | 严重度 | 问题 | 证据 | 影响 |
|---|---|---|---|---|
| 1 | 高 | miniapp 发生 SIGSEGV，崩溃在厂商 JQuick/Falcon 框架 | [实测] core `core-miniapp-3314-1795782045`；gdb：`#0 JQuick::Handler::run` ← `falcon::ServiceApp::sendAppEvent` ← `JQuickFalconEnv::notifyCustomEnvChangeII` ← `setCustomEnvBool` ← `SecondaryStartup::doInitial`；Capframe 日志末尾 `camera pusher thread start` 后 `Killed` | UI/相机入口可能崩溃重启；时间 11-27 20:20 与预览降速窗口重合，是降速的**重要嫌疑**，但尚未证明因果 [推测] |
| 2 | 高 | 无硬件视频编码器 | [实测] MPP 仅 RKVDEC/RKJPEGD；无 `/dev/rkvenc`；`mpp_init(ENC)=-1` | 高清录像只能软编，720p 约 3.3 fps，不可用 |
| 3 | 中 | rkvdec2 probe 时缺少时钟与共享节点 | [实测] dmesg：`failed on clk_get clk_core`、`clk_cabac`、`shared_niu_a/h`、`shared_video_core/cabac` 均 not found | 解码器仍可用，但 DTS/时钟配置不完整，长时间解码可能不稳定 |
| 4 | 中 | `/dev/video33`（rkisp_rawrd2_s）无任何格式 | [实测] `v4l2-ctl -d /dev/video33 --list-formats-ext` 为空 | 无法走 ISP RAW 直读；当前只能关 ISP 后从 rkcif 抓 RAW，导致拍照时 ISP↔RAW 切换 |
| 5 | 中 | CPU 固定 408 MHz（userspace） | [实测] governor=userspace，cur_freq=408000 | 软编、RAW 后处理、UI 都受限；是否是温控/功耗策略需厂商确认 [推测] |
| 6 | 低 | rkcif 启动流时 CSI idx 设置失败 | [实测] dmesg：`rkcif-mipi-lvds: set csi idx 0 fail`（启动后 1 次） | 当前仍能出图；属于时序/配置告警，建议厂商确认 |
| 7 | 低 | GC05A2 / DW9714 DTS 配置缺失 | [实测] `Failed to get reset-gpios`、`could not get default/sleep pinstate`、`dw9714 ... Failed to get xsd-gpios` | 上电/休眠时序依赖默认值，极端情况下可能影响唤醒或对焦 |
| 8 | 低 | WiFi regulatory.db 缺失 | [实测] `Direct firmware load for regulatory.db failed with error -2` | 5GHz 信道/功率表可能不完整 |
| 9 | 低 | 串口未申请到 DMA | [实测] `dw-apb-uart ... failed to request DMA, use interrupt mode` | 调试串口吞吐降低，一般不影响功能 |
| 10 | 观察项 | CMA 131 MB，流式采集时 CmaFree 可到 0 | [实测] 18:52 采集时 CmaFree=0；随后回升到 70,412 kB / 2,852 kB | 属动态占用；若长时间为 0 且分配失败，会触发 ISP/编码异常，需要监控而非直接判 bug |

### 关于“预览降速”的结论

- [既往实测] `rawstress` 5 轮：VGA 前 20.8–21.7 fps → 5MP+RAW 17–18 fps → VGA 后 21.3–22.0 fps，**RAW 抓帧路径不是降速根因**。
- [既往实测] 降速时 sensor 仍 30 fps；重启整机后恢复 29–30 fps；重启 rkaiq 无效。
- [实测] 降速窗口内（11-27 20:20）存在 miniapp SIGSEGV core；两者时间重合。
- [推测] 最可能的解释是 miniapp 崩溃/重启导致 UI 与预览管线短时异常，或崩溃前后伴随资源/驱动状态异常；**目前没有唯一确定的根因**，不能声称已修复。

---

## 5. 修复与改进建议（按优先级）

### P0：处理 miniapp 崩溃
1. 保留 core（当前在 `/userdisk/corefile/core-miniapp-3314-1795782045`），连同 gdb 回溯提交厂商。
2. 在 camwatch/guardian 层记录 miniapp PID 变化与重启次数；崩溃时保存 dmesg 最后 200 行。
3. 复现路径：启动 → `SecondaryStartup::doInitial` → `setCustomEnvBool` → `sendAppEvent`，重点查自定义环境变量通知链是否空指针。

### P1：预览健康检查与自动恢复
1. 拍照/录像结束后做 1 秒帧率采样，低于 10 fps 时依次执行：重开 ISP → 重启 rkaiq → 提示重启。
2. 异常时落盘：`/proc/meminfo`、CmaFree、cpufreq、dmesg tail、每帧 capture/encode/write 耗时。
3. 避免与压测程序（h264bench 等）并行；确保 V4L2 REQBUFS(0) 已执行。

### P2：视频路线
- 放弃 MPP 硬编；若必须录像，按 640×480 软编（约 14 fps）设计，或要求厂商在 kernel/DTS 中启用 rkvenc（仅改用户态无效）。
- 若要 720p 以上，需要厂商提供硬编固件/节点，否则不可行。

### P3：DTS/驱动修复（需厂商）
- 补齐 GC05A2 `reset-gpios`、pinctrl default/sleep，DW9714 `xsd-gpios`。
- 修复 rkvdec2 的 `clk_core/clk_cabac` 与 `shared_niu_*` 引用。
- 确认 rkcif `set csi idx 0 fail` 是否影响多流/重启场景。
- 申请开放 `/dev/video33` 的 RAW readback 格式，避免拍照时关 ISP。

### P4：性能策略
- 确认 408 MHz 是否为温控/功耗策略；若允许，在拍照/录像期间临时提高频率，可显著改善软编与后处理。

---

## 6. 测试产物归档与设备清理记录

### 已复制到电脑

目录：`<PROJECT_ROOT>\device_artifacts_20261128\`

- `cam\`：测试二进制（h264bench、rawstress、focusprobe、drmtest、touchinfo、snap5m、album_new、album_test 等）、测试脚本、测试日志、UI 截图
- `diag\`：历史诊断文本（D.txt、p_D.txt、ps1.txt、pwr1.txt、top1.txt、churn.txt、switch_result.txt、weak.log）
- `corefile\`：Capframe 日志、mountall.log
- `artifacts_20261128.tar`：设备端打包原件

完整性：设备端与本地 tar 的 SHA256 一致：
`0beaa808c8822942130f79cbb9c79c67d5425b080b74e303a1ba588bdcc45f01`

### 已从设备删除（测试输出）

- `/userdisk/cam/`：rawstress.log、stress.log、cycle.log、snap.log、perf.log、wifi_switch*.log、entry.log、所有测试截图 `*.png`、旧构建 `camserve.new`
- `/userdisk/diag/`：D.txt、p_D.txt、ps1.txt、pwr1.txt、top1.txt、churn.txt、switch_result.txt、weak.log
- `/userdisk/corefile/`：Capframe_*.log、mountall.log

### 仍保留在设备（有意保留）

- 正式程序：`camera`、`camera.new`、`camera.sh`、`camserve`、`camwatch`、`boot.sh`、`ui_restart.sh`
- 运行中日志：`camserve.log`、`camwatch.log`、`last_run.log`、`diag/mon.csv`、`diag/app_stats.csv`
- 备份：`camera.bak.*`、`camserve.bak.*`、`camera.sh.bak.20261128`
- 测试工具与脚本：`h264bench`、`rawstress`、`focusprobe`、`drmtest`、`touchinfo`、`snap5m`、`album_new`、`album_test`、`cycle.sh`、`stress.sh`、`rawstress.sh`
- 源码：`album.c`
- 崩溃证据：`core-miniapp-3314-1795782045`（102 MB 实占，521 MB 表观）
- 照片与视频：`/userdisk/photos`、`/userdisk/videos` 未动

> 如需把测试工具、备份或 core 也删除，请确认；工具与脚本可随时从本地归档恢复。

---

## 7. 证据索引

- MPP 能力：`/proc/mpp_service/supports-device`、`/dev` 节点列表
- V4L2：`v4l2-ctl --list-devices`、`-d /dev/video11|29|33 --list-formats-ext`
- 驱动日志：`dmesg`（gc05a2、csi2-dphy3、rkcif、rkisp、mpp、rkvdec2）
- 崩溃：`core-miniapp-3314-1795782045` + `gdb -batch -ex bt /usr/bin/miniapp <core>`
- 内存/频率：`/proc/meminfo`、`/sys/devices/system/cpu/cpufreq/policy0/*`
- 既往压测：`rawstress` 5 轮日志、h264bench/OpenH264 帧率记录、慢速视频文件元数据

---

## 8. 明确的不确定项

1. miniapp SIGSEGV 与预览降速的因果关系未证实，只能确认时间重合。
2. rkvdec2 时钟缺失是否导致实际解码故障，未做长时解码压测。
3. 408 MHz 是否为厂商温控策略，未读取 thermal 配置。
4. GC05A2 黑电平 64、Bayer GRBG、DNG ColorMatrix 均为工程估计/临时值，非厂商校准。
5. 没有厂商原理图、DTS 源文件与闭源库符号，部分结论只能到“运行时证据”层级。

---

## 9. 修复实施记录（2026-11-28）

### 已实施（用户态可修复项）

对应报告 P1，改动文件 `<PROJECT_ROOT>\cam\camera.cpp`：

1. 新增 `measure_preview_fps()`：采样预览出帧数，计算实际 fps。
2. 新增 `preview_diag_dump()`：低帧率时追加写入 `/userdisk/cam/preview_slow.log`，内容包括时间、fps、`MemAvailable`、`CmaTotal/CmaFree`、`scaling_cur_freq/governor`、`dmesg` 尾部 15 行。
3. 新增 `preview_recover()`：关闭并重开 ISP、重新配置 640×480×4、重建预览映射，再测 800 ms；仍低于 10 fps 则返回失败，只记录“restart needed”，不自动重启整机。
4. 拍照路径：RAW/DNG/JSON 落盘并恢复预览后，做 600 ms 帧率检查；低于 10 fps 时执行一次 ISP 重开恢复。
5. 主循环：连续 2 秒低于 10 fps 时落盘一次诊断；连续 3 秒且不在录像时尝试一次恢复，60 秒冷却，避免反复重开。

### 部署与验证

- 新二进制：`/userdisk/cam/camera`（本地 `camera.health`，SHA256 本地/设备一致）
- 旧二进制备份：`/userdisk/cam/camera.bak.health.20261128`
- `camera.new` 未被覆盖，父任务的在途构建仍保留
- 离线 DNG 自检：`camera --rawdng` 返回 `DNG ok 2592x1944 bytes=10078636`
- 真机 `camera.sh --shot` 冒烟：`camera rc=0`，生成 `IMG_20261128_190535_120.jpg/.raw/.dng/.json`；日志无 `PHOTO preview slow`、无 `PREVIEW recover`，说明正常帧率下健康检查不会误触发

### 仍无法在本机修复（需厂商/内核）

- P0 miniapp SIGSEGV：崩溃在闭源 JQuick/Falcon 框架，只能保留 core 与回溯提交厂商；已在报告中记录。
- P2 硬件编码：固件没有 rkvenc 节点，MPP 无编码器，用户态无法补齐。
- P3 DTS/驱动：GC05A2/DW9714 gpio、rkvdec2 时钟、`/dev/video33` 格式均需内核/DTS 源码。
- P4 408 MHz 调频：需先确认是否为厂商温控/功耗策略，未擅自修改。

### 现场排查方法

出现降速时查看：

```sh
cat /userdisk/cam/preview_slow.log
grep -E "PHOTO preview|PREVIEW recover" /userdisk/cam/last_run.log
cat /userdisk/cam/perf.log | tail -30
```

若 `preview_slow.log` 显示 `fps` 长期低于 10 且 `PREVIEW recover end` 仍低，按报告 P0 方向检查 miniapp 是否刚崩溃重启。

---

## 10. 芯片特调记录（2026-11-28 晚）

### 10.1 CPU 频率实测

测试负载：`h264bench 640 480 150 1500000 4`（OpenH264，150 帧，4 线程）。

| CPU 频率 | 编码帧率 | SoC 温度 |
|---|---|---|
| 408 MHz | 21.85 fps | 43.1°C |
| 1.416 GHz | 50.39 fps | 47.2°C |

- 当前 governor：`performance`，固定 1.416 GHz。
- 结论：CPU 侧已处于最高性能档；提频对软编约有 2.3 倍收益，代价是温度上升约 4°C。
- 若切到 `userspace` 可写 `scaling_setspeed`；`performance` 下写入会返回 `Invalid argument`。

### 10.2 ISP IQ 特调（cproc）

- 原厂 `cproc`：`brightness=128, contrast=128, saturation=128, hue=128`。
- 特调值：`brightness=132, contrast=134, saturation=134, hue=128`。
- `/etc` 为 erofs 只读；采用 bind mount：
  - 源目录：`/userdisk/iqfiles_tuned`
  - 挂载点：`/etc/iqfiles`
  - 原厂备份：`/etc/iqfiles/gc05a2_default_default.json.bak.20261128`（不可写，实际原文件在只读层，重启自动恢复）
- 应用后 `/etc/iqfiles/gc05a2_default_default.json` 的 MD5：`5927364362e0d3a1755a7dd4627e0334`；原厂 MD5：`83b3a23ef2bd627e876e5b9fd7e83768`。

### 10.3 A/B 样张对比

同场景、间隔 14 秒：

| 样张 | 文件 | 平均 R/G/B | 亮度均值 | 对比度(std) | 归一化饱和度 |
|---|---|---|---|---|---|
| A 原厂 IQ | `IMG_20261128_200653_588.jpg` | 144.7/132.0/126.3 | 135.2 | 54.0 | 0.144 |
| B 特调 IQ | `IMG_20261128_200707_913.jpg` | 151.2/139.2/134.2 | 142.2 | 56.1 | 0.133 |

- 亮度 +5.2%，对比度 +3.9% [实测，基于 JPEG 像素统计]。
- 归一化饱和度从 0.144 降到 0.133，但这套指标会随亮度升高而下降，不能直接判定饱和度变低 [推测]。
- A/B 间隔 14 秒，AE/AWB 可能已微调，统计值只作参考，最终以目视样张为准。
- 对比图：`<PROJECT_ROOT>\vendor_analysis\ab\AB_compare.jpg`
- 原图：`ab\IMG_20261128_200653_588.jpg`（A）、`ab\IMG_20261128_200707_913.jpg`（B）

### 10.4 当前状态与回滚

- 特调 IQ 已通过 bind mount 生效，`rkaiq_3A_server` 已重启并加载。
- 重启设备会自动回到原厂 IQ（bind 不持久）。
- 立即回滚：

```sh
umount /etc/iqfiles
killall rkaiq_3A_server
setsid /usr/bin/rkaiq_3A_server </dev/null >/dev/null 2>&1 &
```

- 若要开机保持特调，需要在 `rkaiq_3A_server` 启动前执行 bind mount；当前未做持久化，避免影响父任务与恢复路径。

### 10.5 回滚记录（2026-11-28）

- 已执行 `umount /etc/iqfiles`，返回 0。
- `/etc/iqfiles/gc05a2_default_default.json` MD5 恢复为原厂 `83b3a23ef2bd627e876e5b9fd7e83768`。
- 已重启 `rkaiq_3A_server`（PID 1626），确认无 iqfiles bind mount。
- 特调 JSON 仍保留在 `/userdisk/iqfiles_tuned` 与电脑端 `vendor_analysis/iq_gc05a2_tuned.json`，需要时可重新挂载；A/B 样张保留在 `vendor_analysis/ab/`。

---

## 11. WiFi 质量优化（2026-11-28）

### 11.1 依据：上周留下的脚本与日志

- `weak_on.sh`：`iw set bitrates legacy-5 6`（限到 6Mbps）、`power_save on`、`txpower 300`（3dBm）。
- `weak_off.sh`：`iw set bitrates`（清除限速）、`power_save off`、`txpower auto`。
- `wifi_switch.log` / `wifi_switch2.log`：记录过 5G `<WIFI_SSID_5G>`（5200，-65dBm）与 2.4G `<WIFI_SSID>`（2422）之间切换。

### 11.2 根因与实测

优化前（5G，5200MHz）：

- 下载吞吐 0.98–1.64 MB/s，`iw link` 的 rx bitrate 长期显示 6.0 MBit/s。
- 网关 ping 平均 10.6ms，最大 122ms，偶发 5% 丢包。
- `iw station dump` 的 tx retries 曾达到 36,784（重传率约 65%）。

执行 `wifi_restore.sh`（核心是 `iw dev wlan0 set bitrates` 清除上周的 6Mbps 限速）后：

| 指标 | 优化前 | 优化后 |
|---|---|---|
| 下载吞吐 | 0.98–1.64 MB/s | 5.63–5.95 MB/s |
| 网关 ping 平均 | 10.6 ms | 2.85 ms |
| ping 最大 | 122 ms | 7.0 ms |
| 丢包 | 偶发 5% | 0% |

结论：上周弱网脚本留下的 6Mbps 限速未完全恢复，是最可能的主因 [实测关联，链路本身也有波动，不能排除环境变化贡献]。

### 11.3 配置修正

- `<WIFI_SSID>` 的 `scan_freq` 原为 `2457`，但 AP 实际在 `2422`，导致 2.4G 扫不到；已改为 `2422`。
- 删除占位网络 `SSID/PASSWORD`（原 network id 0）。
- `power_save` 关闭，`Tx-Power=20 dBm`。
- 新增 `/userdisk/cam/wifi_restore.sh`（电脑端 `cam/wifi_restore.sh`），按 SSID 动态查找 network id，可在弱网测试后一键恢复。
- 注意：本机 wpa_supplicant 不支持全局 `power_save=0` 字段，写入会导致配置解析失败、WiFi 起不来；必须用 `iw dev wlan0 set power_save off`。该字段已移除。

### 11.4 当前无法软件解决的部分

- 5200MHz 同信道存在 `DIRECT-31-huawei`，信号 -47dBm，比当前 AP 强约 10dB；这是高重传的主要外部原因。建议把路由器 5G 换到 149–165 等干净信道，或调整设备位置。
- 2.4G 无法稳定评估：`wifi-manager` 有多个实例（3842/3698/598），会在手动切网后立即拉回 5G。2.4G AP 本身兼容（WPA2-PSK/CCMP、HT20、-56dBm），如需评估必须先停掉全部 manager 实例。
- 内核无 BBR（仅 reno/cubic）；`iw reg set CN` 因缺少 regulatory.db 不生效，country 仍为 00。

### 11.5 归档

- 日志与最终配置：`vendor_analysis/wifi_20261128/`
- 恢复脚本：`/userdisk/cam/wifi_restore.sh`、`cam/wifi_restore.sh`
- 设备上的临时测试脚本已删除，只保留 `wifi_restore.sh`。




