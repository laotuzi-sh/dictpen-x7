# 01 · 硬件与固件事实

> 本文只记录**实测得到**的设备事实。型号/固件不同的机器请重新采集，不要照抄偏移。

## 1. 设备基线

| 项目 | 值 | 来源 |
|---|---|---|
| 型号 | 网易有道词典笔 X7，`YDPX7-1` | 系统属性 / OTA 请求 |
| SoC | Rockchip RK3562（`rockchip,rk3562-orange-v10`） | `/proc/device-tree/compatible` |
| CPU | 4×Cortex-A53，最高 1.416 GHz（厂商默认可能锁在 408 MHz） | `cpuinfo` / `cpufreq` |
| 内存 | 1,016,288 kB（约 1 GB），CMA 128 MB | `/proc/meminfo` |
| 存储 | eMMC 24 GB，`/userdisk` 可用约 17 GB | `df -h` |
| 系统 | Buildroot 2021.11，Linux 5.10.160，aarch64 | `uname -a` |
| 屏幕 | 960×266 MIPI-DSI（横屏物理面板） | DRM modes |
| 相机 | GalaxyCore GC05A2，5 MP，2-lane MIPI，`pixel_rate 180.4 MHz` | `dmesg` |
| 对焦 | DW9714 VCM | `dmesg` |
| ISP | rkisp（ISP clk 297 MHz） | `dmesg` |
| 默认 USB | 仅 MTP（VID `2207`），无 ADB / loader 节点 | `lsusb` / PnP |
| 系统分区 | 只读（erofs/squashfs 类），A/B 双槽 | `mount` / `cmdline` |
| OTA | 明文 HTTP，无 TLS | 抓包 |

## 2. 分区布局

`parameter.txt` 中的 GPT 布局（以设备 `fdisk` 输出为准）：

| 分区 | 作用 | 备注 |
|---|---|---|
| `uboot_a` / `uboot_b` | U-Boot | A/B |
| `trust_a` / `trust_b` | OP-TEE / ATF | A/B |
| `misc` | 启动控制块（slot、bootonce 等） | 写入前必须备份 |
| `boot_a` / `boot_b` | FIT 内核 + DTB | 32 MB |
| `recovery` | 恢复系统 | 保留 |
| `system_a` / `system_b` | 只读系统 | 各 2,560 MB（`0x00500000` 扇区） |
| `userdata` | 应用数据 `/userdata` | 256 MB |
| `userdisk` | 用户盘 `/userdisk` | 约 23.7 GB，增长分区 |

> 实测 `p9 == p10`、`p6 == p7`（A/B 两槽同为 4.8.6），这是正常的"同版本双槽"。

## 3. RKFW / RKAF 容器

官方 OTA 包是一个 RKFW 容器，内部是 RKAF 分区表 + 各分区数据：

```text
+--------+  RKFW 头
| RKAF   |  分区表（header 0x8C，每个 entry 0x70）
| entry0 |  package-file
| entry1 |  bootloader (MiniLoaderAll.bin)
| entry2 |  parameter
| entry3 |  install.img
| entry4 |  uboot_a
| entry5 |  boot_a
| entry6 |  system_a
+--------+
| CRC32  |  末尾 4 字节
| MD5    |  末尾 32 字节
```

实测（`fw_4.8.6.img`，236,964,426 B）：

| 项 | 值 |
|---|---|
| `RKAF` 魔数偏移 | 363,046 |
| RKAF 段长度 | 236,601,344 |
| 分区数 | 7 |
| `install.img` 偏移 / 大小 | 733,734 / 6,291,456 |
| `system_a` 数据偏移 | 21,362,688，长度 215,236,986 |
| 整包 CRC 参数 | Rockchip CRC32，poly `0x04C10DB7` |

另一个包 `fw_full_4.8.6.img`（951,820,874 B）结构与偏移完全一致，只是 `system_a` 是 4.8.0→4.8.6 的大差分。

> **不要**用"文件大小 - 36"之类的猜测去定位 CRC；以实际解析结果为准。

## 4. `install.img` 内部

`install.img` 是一个 6 MB 的 ext4 镜像（block size 1024），安装器脚本与二进制都在根目录：

| 路径 | inode | 大小 | 说明 |
|---|---|---|---|
| `/ydupdate_ab_ota.sh` | 38 | 235 B | OTA wrapper，占 1 个 4096 B 块 |
| `/update_engine` | 37 | 104,144 B | 安装器 ELF |
| `/ota_download` | 36 | 113,544 B | 下载器 ELF |

关键点：`ydupdate_ab_ota.sh` 的 `i_size` 只有 235，但它占用一个完整块。因此：

- 可以原地写入最多 4096 B，**不需要扩块**；
- 只改 `i_size` 与块内容即可，ext4 元数据不动；
- 用 235 B 的 bootstrap 拉取远端 payload 是最稳的做法。

## 5. `system_a` 是差分，不是完整 rootfs

`system_a` 数据段以 `HDIFF19` 开头，`oldDataSize != 0`，说明它是**补丁**，必须叠加在 4.8.0 / 4.8.5 的原始 rootfs 上才能得到 4.8.6。

这意味着：

- 不能直接把它当完整镜像刷进 `system_b`；
- 想在系统层做持久化改动，要么拿到原始 rootfs 基线，要么走 `install.img` 安装期注入；
- 官方只发差分，不提供完整包。

## 6. 启动链与 FIT

`boot_a.img` 是 32 MB 的 FIT 镜像，内含 kernel、DTB、ramdisk（视配置）。`misc` 分区保存 A/B 槽位的启动控制信息。

常用的只读检查：

```bash
cat /proc/cmdline                  # root= 与 androidboot.slot_suffix=
cat /proc/partitions
cat /proc/device-tree/model
ls -l /sys/firmware/devicetree/base/
```

改 `boot`/`misc` 前务必：

1. 完整备份 `boot_a`、`boot_b`、`misc`、`uboot_a`；
2. 确认当前活动槽；
3. 只改非活动槽；
4. 保留 Maskrom 恢复路径。

---

下一篇：[02 · OTA 协议与注入](02-ota-protocol.md)
