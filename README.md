# 有道词典笔 X7 逆向研究与自研系统（RK3562）

> 面向**自有设备**的逆向工程与功能扩展记录：OTA 差分链路复刻、ADB / SSH 通道、自研相机应用（预览 / 拍照 / 录像 / 相册 / RAW + DNG）、GC05A2 720p60 传感器模式、RKVENC 硬件编码器恢复。

![platform](https://img.shields.io/badge/SoC-RK3562-blue)
![kernel](https://img.shields.io/badge/kernel-5.10.160-informational)
![device](https://img.shields.io/badge/device-YDPX7--1-lightgrey)
![license](https://img.shields.io/badge/license-MIT-green)

---

## ⚠️ 先读这一段

本仓库的所有内容都来自**对本人自购设备的只读分析与本地改造**，目的是研究嵌入式 Linux 设备的启动、OTA、相机与编码链路，并把这套设备变成一台可编程的便携相机 / 终端。

- **不包含任何厂商固件、整机镜像、备份镜像、私钥或账号凭据**；
- **不针对任何第三方设备**，也不提供绕过他人设备鉴权的方法；
- 刷写引导分区、内核、A/B 槽位**有不可逆变砖风险**，仓库内所有脚本都**不保证**在你的设备上安全；
- 设备型号、固件版本不同，寄存器、分区表、设备树都可能不同，**不要照抄地址与偏移**；
- 仓库里的结论标注了证据等级：`[实测]`、`[既往实测]`、`[推测]`。请按等级采信。

完整声明见 [NOTICE.md](NOTICE.md)。

---

## 这个仓库是什么

一台 2025 款网易有道词典笔 X7（型号 `YDPX7-1`）本质上是一台：

- **SoC**：Rockchip RK3562（4×Cortex-A53，Mali-G52，1 TOPS NPU）
- **内存 / 存储**：1 GB LPDDR4 + 24 GB eMMC（`/userdisk`）
- **系统**：Buildroot 2021.11，Linux 5.10.160，A/B 双系统槽
- **屏幕**：960×266 MIPI-DSI
- **相机**：GalaxyCore GC05A2 5 MP（2592×1944，2-lane MIPI），DW9714 VCM 对焦
- **默认状态**：无 ADB、无串口、USB 仅 MTP，系统分区只读，OTA 走明文 HTTP

本仓库记录了把它从"封闭词典笔"改造成"可 root、可跑自研相机、可拍 RAW、可硬编 H.264"的完整过程，包含可复用的源码、脚本、解析工具与实测报告。

---

## 成熟成果一览

| 模块 | 状态 | 代码 / 文档 | 说明 |
|---|---|---|---|
| 固件结构与 OTA 协议复刻 | ✅ 真机验证 | [`src/ota`](src/ota) · [docs/02](docs/02-ota-protocol.md) | RKFW/RKAF 解析、分区表、HDIFF19 差分、明文 `checkVersion` 接口、伪造元数据下发 |
| OTA 诊断注入（`install.img`） | 🟡 链路走通、脚本未生效 | [`src/ota/build_diagnostic_ota.py`](src/ota/build_diagnostic_ota.py) · [reports/handover-ota.md](reports/handover-ota.md) | 原地改 ext4 内的 `ydupdate_ab_ota.sh` / `update_engine` / `ota_download`，重算分段 MD5；`exit 1` 作为不变砖安全阀 |
| ADB / SSH 通道与开机持久化 | ✅ 真机验证 | [`src/hooks`](src/hooks) · [docs/03](docs/03-access-root.md) | `adb shell auth` 全局鉴权、`/tmp/.adb_auth_verified` 免密标记、S99 钩子、sshd 2222、网络优化守护 |
| 自研相机应用 | ✅ 真机验证 | [`src/camera/camera.cpp`](src/camera/camera.cpp) · [docs/04](docs/04-camera.md) | 960×480 逻辑画布 / 480×960 物理屏、预览、5MP 拍照、录像、相册、触摸与按键、看门狗 |
| RAW + DNG 拍照 | ✅ 真机验证 | [`src/raw`](src/raw) · [docs/05](docs/05-raw-dng.md) | `/dev/video11` BA10 2592×1944，stride 3328，GRBG，JPEG + `.raw` + `.dng` + `.json` 四件套 |
| GC05A2 720p60 传感器模式 | 🟡 根因已定位、已重编待复测 | [`src/sensor/gc05a2_720p.c`](src/sensor/gc05a2_720p.c) · [reports/debug-isp-720p-black.md](reports/debug-isp-720p-black.md) | 720p RAW 可出 60 fps，但 ISP 全黑；根因是 `0x0084` 写序错误导致 MIPI/模拟寄存器未生效 |
| RKVENC 硬件编码器恢复 | 🟡 内核已 probe、编码待系统实测 | [`src/boot`](src/boot) · [docs/07](docs/07-rkvenc.md) | 自建 DTB（`rkvenc@ff360000`）+ 重编 `rk_vcodec.ko`（`ROCKCHIP_MPP_RKVENC2`），`mpp_rkvenc2` 已 probing finish |
| 高清录像可行性边界 | ✅ 结论已证 | [docs/08](docs/08-hd-video-feasibility.md) · [reports/hd-video-evidence.md](reports/hd-video-evidence.md) | RK3562 硬编上限 1080p60；GC05A2 全尺寸 30 fps、720p binning 60 fps；**5MP60 不成立** |
| 全量备份与恢复方法 | ✅ 实践过 | [docs/10](docs/10-backup-restore.md) | 12 个分区逐卷备份、分块校验、在线快照注意事项、Maskrom 恢复顺序 |
| 源码级缺陷审计 | ✅ 只读审计 | [docs/09](docs/09-bug-audit.md) | 看门狗误杀、无鉴权删除接口、XSS、启动钩子被改写、CMA 耗竭等 |
| **内核模块 ABI 对齐方法论** | ✅ 真机验证 | [`src/abi`](src/abi) · [docs/12](docs/12-kernel-module-abi.md) | `vermagic` 一致但结构体错位：反汇编 + 探针模块双向比对，锁定 3 处配置差异 |
| **USB 主机存储（OTG U 盘）** | 🟡 挂载读写成功、卸载崩溃 | [`src/abi/offp`](src/abi/offp) · [docs/11](docs/11-usb-storage.md) | 11 个存储模块重编对齐后全部装载成功、vfat 读写正常；`umount` 仍会 panic（未定位） |
| 实验期部署 / 诊断脚本 | 🧪 一次性脚本 | [`src/deploy`](src/deploy) | 123 个用于内核模块、USB、pstore、分区实验的脚本，路径需自行适配 |
| 操作手册（Word） | 📄 成稿 | [`docs/manuals`](docs/manuals) | 4 份 docx：Root 与相机实操手册、Root 持久化说明、相册方案、OTA/root 资料整理（已脱敏） |

> 状态含义：✅ 已在真机跑通并留存证据；🟡 关键路径已验证、仍有一步待复测；🧪 实验过程产物，不保证可直接复用。

---

## 先看这几条硬结论

1. **OTA 是明文 HTTP，`sign` 只绑设备 `mid`**，不绑版本与时间戳。改 `version` 就能拿到任意版本的差分包信息；改 `mid` 会被拒。这就是整条注入链路的入口。

2. **差分包的 `system_a` 是 HDIFF19 补丁，不是完整 rootfs**。所以要改系统，只能走 `install.img` 里的安装脚本/安装器，或者从设备把原始分区读出来做基线。

3. **`install.img` 是唯一低风险注入点**：安装期只校验 system 分区内容，不校验 `install.img` 自身；脚本在 ext4 里只占 1 个块（4096 B），可以在 235 B 的 bootstrap 限制内做"拉取 payload 再执行"。

4. **`exit 1` 是安全阀**：让安装被判失败 → 不切换启动槽 → 重启回原系统。改成 `exit 0` 可能切到没写完的槽位。

5. **`adb` 是全局鉴权，不是只拦 shell**。14 个端口经 `adb forward` 全部返回同一句提示，所以 shell / pull / forward / reboot 全废。免密标记 `/tmp/.adb_auth_verified` 在 tmpfs 里，重启即失效，必须靠开机钩子重建。

6. **720p 全黑的根因不是 ISP 不行，是 sensor 写序错了**：720p 模式寄存器在 `0x0084=0x01`（模拟关闭）时写入，MIPI/模拟配置没生效，每帧 CRC 错。修法是在模式表首部加 `{0x0084,0x21}`、尾部恢复 `{0x0084,0x01}`。

7. **"5MP + 60 fps" 不成立**：GC05A2 全尺寸 2592×1944 只有 30 fps，60 fps 只存在于 binning 的 1280×720 模式；RK3562 硬编上限是 1080p60。合理目标是"720p60"与"1080p/1440×1080@30"两个独立模式。

8. **`vermagic` 对得上，模块也可能一装就重启**。本内核 `CONFIG_MODVERSIONS` 关闭，`insmod` 只校验版本号，**不校验结构体布局**。厂商编译树里 `GENERIC_MSI_IRQ` / `BLK_CGROUP` / `CGROUP_WRITEBACK` 三项为 `y`，但运行内核是 `n`，于是 `struct device` 差 0x18、`request_queue` 差 0x20、`inode` 差 0x10 —— 任何 out-of-tree 模块都会静默越界。这是这台设备所有"模块装不上/一装就崩"问题的共同病根。

9. **USB 主机存储能挂载读写，但卸载必崩**。11 个存储模块按上述方法对齐后全部 `insmod` 成功，`mkfs.vfat` + 挂载 + 8 MB 读写正常；`umount` 稳定触发 `fat_put_super → iput` 崩溃，说明还有 `address_space` / inode 生命周期层面未对齐。当前唯一稳定用法是**只读挂载、用完直接断电**。

---

## 仓库结构

```text
dictpen-x7/
├── README.md
├── NOTICE.md                  # 免责声明与使用边界
├── LICENSE                    # MIT（仅覆盖本仓库自研代码）
├── docs/                      # 专题文档（建议按序阅读）
│   ├── 01-hardware-and-firmware.md
│   ├── 02-ota-protocol.md
│   ├── 03-access-root.md
│   ├── 04-camera.md
│   ├── 05-raw-dng.md
│   ├── 06-720p60-sensor.md
│   ├── 07-rkvenc.md
│   ├── 08-hd-video-feasibility.md
│   ├── 09-bug-audit.md
│   ├── 10-backup-restore.md
│   ├── 11-usb-storage.md
│   ├── 12-kernel-module-abi.md
│   ├── external/              # 外部参考资料（保留原作者署名）
│   ├── manuals/               # 成稿 Word 手册（4 份，已脱敏）
│   └── BUILD.md
├── src/
│   ├── camera/                # 自研相机：camera.cpp / camserve.c / camwatch.c / 诊断脚本
│   ├── sensor/                # GC05A2 驱动改造与 720p60 模式表
│   ├── boot/                  # DTB/DTS、FIT、misc、RKVENC 构建与加载
│   ├── kernel/                # 内核模块布局与 rkvenc 审计工具
│   ├── abi/                   # 内核模块 ABI 对齐：探针模块、偏移反汇编、厂商 .config
│   ├── diag/                  # 诊断工具：IQ 比对、pstore/oom 分析、720p 回归脚本
│   ├── docs-tools/            # 生成上面那几份 Word 手册的脚本（python-docx）
│   ├── vendor/                # 厂商 IQ 标定数据与 WiFi 频段试验
│   ├── ota/                   # RKAF/HDIFF/ext4 解析、诊断包构建、OTA 服务端
│   ├── raw/                   # BA10 解包、DNG 封装、RAW 压力测试
│   ├── hooks/                 # 开机钩子、ADB 免密、SSH、网络优化
│   ├── rig/                   # 长周期监控、弱网探测、相册查看器
│   ├── deploy/                # 实验期部署/诊断脚本（一次性）
│   └── ...
├── reports/                   # 实测报告与证据
│   ├── vendor-analysis-20261128.md
│   ├── hd-video-evidence.md
│   ├── debug-isp-720p-black.md
│   ├── usb-storage-progress.md
│   ├── handover-ota.md
│   ├── reverse-report/        # 完整逆向报告（HTML，可离线打开）
│   └── iq/                    # 720p LSC 标定补丁
└── evidence/                  # 设备端原始日志（已脱敏）
    ├── hd-20261128/           # 高清录像可行性取证（设备信息 / dmesg / 探测）
    ├── camera-logs/           # 相机压测、抓帧、切机日志
    ├── kernel-logs/            # 崩溃与 ramoops 记录
    ├── pstore/                 # 开机 panic 记录
    └── wifi-20261128/          # 频段试验日志
```

---

## 快速开始

### 0. 先只读

```bash
# 确认机型、内核、分区、相机节点（不需要 root）
uname -a
cat /proc/device-tree/model
cat /proc/partitions
ls -l /dev/video*
cat /proc/mpp_service/supports-device
```

### 1. 建立可回退通道（必须先做）

- 先完成一次**逐分区全量备份**，并按 [docs/10](docs/10-backup-restore.md) 校验；
- 确认当前启动槽：`cat /proc/cmdline` 里的 `root=/dev/mmcblk0pN` 与 `androidboot.slot_suffix`；
- 任何时候**只动非活动槽**，且保留原厂 boot / uboot 镜像与 Maskrom 入口。

### 2. 相机

```bash
# 设备上（路径按你的部署调整）
sh /userdisk/cam/camera.sh              # 进入相机页
sh /userdisk/cam/camera.sh --shot       # 拍照（JPEG + RAW + DNG + JSON）
sh /userdisk/cam/camera.sh --rec 10     # 录 10 秒
sh /userdisk/cam/camera.sh --rawdng     # 离线 DNG 自检
```

### 3. 720p60 传感器模式

```bash
# 设备端 chroot 内交叉/本地编译（详见 docs/06）
sh /userdisk/gc05a2build/build_720_rename.sh
sh /userdisk/gc05a2build/load_gc05a2.sh     # 开机钩子会调用
v4l2-ctl -d /dev/video11 --list-formats-ext # 应出现 1280x720
```

### 4. OTA 诊断包

```bash
# PC 端
python src/ota/build_diag2.py       # 生成 fw_4.8.6_diag2.img + ota_diag2.json
python src/ota/verify_segments.py   # 逐段 MD5 + 整包校验
python src/ota/run_ota2.py --ip 192.168.137.1
```

> 固件镜像**不在仓库内**。你需要自己从设备/官方 OTA 取得差分包，并确保型号与版本匹配。

### 5. USB 主机存储（OTG U 盘）

```bash
# 前提：带 OTG 角色识别的 Type-C 转接头，插上 U 盘
cd /userdisk/usbmods
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 nls_iso8859-1 nls_utf8 \
         fat vfat exfat usb-storage; do insmod ./$m.ko; done
dmesg | tail -20                 # 应看到 usb-storage + /dev/sdX
mount -t vfat /dev/sda1 /mnt     # 只读挂载更安全：-o ro
```

> ⚠️ **不要 `umount`**：当前会稳定 panic（见 [docs/11](docs/11-usb-storage.md)）。拷完直接断电。

---

## 这个仓库**不包含**什么

- ❌ 官方固件、整机镜像、分区备份（版权与体积原因）
- ❌ 厂商 SDK、`mpp/`、`openh264/`、内核源码树（请从 Rockchip / 上游获取）
- ❌ 可执行二进制、`.ko`、`.dtb`（请按 `docs/BUILD.md` 自行构建）
- ❌ SSH 私钥、设备口令、序列号、MAC、家庭网络信息、邻居 AP 扫描结果
- ❌ 任何可用于访问他人设备的东西

> 例外说明：`src/abi/vendor_headers/` 仅保留 3 个 GPL 头文件
> （`linux/module.h`、`asm/module.h`、`linux/vermagic.h`）与厂商 `.config`，
> 目的是让人能复现"配置差异导致 ABI 错位"这件事，不构成 SDK 分发。

---

## 文档索引

| 文档 | 内容 |
|---|---|
| [01 硬件与固件](docs/01-hardware-and-firmware.md) | 设备事实、RKFW/RKAF 布局、分区表、HDIFF19 |
| [02 OTA 协议与注入](docs/02-ota-protocol.md) | 明文接口、元数据伪造、`install.img` 原地改包、安全阀 |
| [03 访问、root 与开机钩子](docs/03-access-root.md) | ADB 鉴权、免密标记、SSH、S99 持久化、风险 |
| [04 自研相机](docs/04-camera.md) | 架构、V4L2/DRM/输入、拍照/录像/相册、看门狗 |
| [05 RAW 与 DNG](docs/05-raw-dng.md) | BA10 解包、stride、Bayer、黑/白电平、DNG 标签 |
| [06 720p60 传感器模式](docs/06-720p60-sensor.md) | 全黑根因、寄存器写序、IQ LSC 补丁、验证方法 |
| [07 RKVENC 硬编恢复](docs/07-rkvenc.md) | DTB 节点、`rk_vcodec.ko` 重编、加载与回滚 |
| [08 高清录像可行性](docs/08-hd-video-feasibility.md) | 硬编/软编边界、目标矩阵、验收标准 |
| [09 缺陷审计](docs/09-bug-audit.md) | 源码级 bug 清单与触发条件 |
| [10 备份与恢复](docs/10-backup-restore.md) | 逐分区备份、在线快照、Maskrom 恢复 |
| [11 USB 主机存储](docs/11-usb-storage.md) | OTG U 盘、存储栈模块对齐、`umount` 崩溃与规避 |
| [12 内核模块 ABI 对齐](docs/12-kernel-module-abi.md) | 反汇编取证、探针模块、三处配置差异、验证流程 |
| [BUILD](docs/BUILD.md) | 工具链、依赖、构建步骤与已知坑 |
| [外部资料](docs/external/adb-access-vendor-method.md) | 社区 ADB 鉴权绕过方法（原作者署名，非本项目成果） |
| [Word 手册](docs/manuals) | Root/相机实操手册、Root 持久化、相册方案、OTA/root 资料整理 |

---

## 参考与致谢

- Rockchip RK3562 官方规格（1080p60 H.264 编码能力）
- Linux 上游 `gc05a2` 驱动与 1280×720@60 模式表
- 公开的 `ydpen-toolkit` / `pen-term` 社区项目（仅作交叉参考，未复制其代码）

---

## License

本仓库中**由本项目原创的代码与文档**采用 [MIT License](LICENSE)。
厂商固件、Rockchip SDK、OpenH264、MPP 等第三方组件的版权归各自权利人所有，本仓库不包含也不重新分发它们。
