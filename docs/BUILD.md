# BUILD · 工具链与构建

> 本仓库只放**自研代码**，不含厂商 SDK、内核源码树、OpenH264/MPP 库和固件。
> 因此下面的命令是"骨架 + 关键开关"，具体链接参数要按你的 SDK 调整。

## 1. 工具链

| 工具 | 版本 / 说明 |
|---|---|
| aarch64 交叉编译器 | 与设备内核一致：`aarch64-none-linux-gnu-gcc 10.3.1`（厂商构建内核用的就是它） |
| 设备端 gcc | 设备 chroot 内有 gcc，可直接编小模块（作者用它编 `.ko`） |
| Python | 3.8+，**无第三方依赖**（OTA/RAW 工具只用标准库） |
| `dtc` | 设备树编译/反编译 |
| `adb` | 任意较新版本 |
| `ffmpeg` | 设备端用于封装/预览解码 |

镜像本地调试可用 WSL / Linux；Windows 下 `src/ota/*.ps1` 需要 PowerShell 7+。

## 2. 相机

`camera.cpp` 是单文件，依赖：

- `stb_image_write.h`、`cn_font.h`（仓库内）；
- OpenH264（`codec_api.h`）；
- 可选：Rockchip MPP（`rk_mpi.h` 等），用 `-DHAVE_MPP` 打开；
- libdrm、linux headers。

骨架：

```bash
aarch64-none-linux-gnu-g++ -O2 -std=c++17 \
  -I<sdk>/include -I<sdk>/include/openh264 -I<sdk>/include/rockchip \
  camera.cpp \
  -L<sdk>/lib -lopenh264 -ldrm -lpthread -lm \
  -DHAVE_MPP -lrockchip_mpp \
  -o camera
```

注意：

- 目标设备是 **aarch64 + glibc**，不要用 musl；
- `librockchip_mpp.so` 的 ABI 必须与设备上的 `mpp_service` 匹配；
- `cn_font.h` 很大（约 230 KB），是生成文件，不要手改；
- 如果不编 MPP，去掉 `-DHAVE_MPP` 与 `-lrockchip_mpp`。

## 3. 720p60 传感器模块

必须在**与设备内核同版本**的源码树里编，且用设备 chroot 的 gcc 最稳：

```bash
# 设备上（chroot 内）
cd /userdisk/gc05a2build/kernel-develop-5.10
make ARCH=arm64 rk3562_linux_dictpen_defconfig
make modules_prepare
make M=drivers/media/i2c gc05a2_720.ko
```

改名技巧（详见 `src/sensor/build_720_rename.sh`）：

- `driver.name` 改成 `gc05a2_720`；
- `of_match_table` 保持与原厂一致；
- 这样可以在不 `rmmod` 原厂模块的情况下 `unbind` + `insmod` 并排绑定。

加载：`src/boot/load_gc05a2.sh`（开机钩子调用）。

## 4. RKVENC 模块

```bash
# 设备 chroot / 同版本内核树
sh src/boot/build_venc_dictpen.sh
# 产物：/userdisk/gc05a2build/rk_vcodec_dictpen.ko
```

关键开关：

```sh
scripts/config --module ROCKCHIP_MPP_SERVICE
scripts/config --enable ROCKCHIP_MPP_RKVENC2
scripts/config --disable MODVERSIONS
scripts/config --disable MODULE_SIG
```

> `vermagic` 必须与设备内核完全一致；`MODULE_SIG` 关掉后仍可能被内核策略拒绝，先看 `dmesg`。

## 5. 设备树

```bash
dtc -I dts -O dtb -o dtb_venc.dtb dtb_venc.dts
# 或者用 FIT 重打包工具
python src/boot/parse_fit.py boot_a.img
python src/boot/repack_fit.py --help
```

改 DTB 的建议：

1. 先 `dtc -I dtb -O dts` 反编译原厂 DTB，保留原始文件；
2. 只加节点，不改无关部分；
3. 用 `check_dtb.py` 校验节点与 compatible；
4. 只写非活动槽，保留原 boot。

## 6. OTA 工具

```bash
python src/ota/build_diagnostic_ota.py   # Round 1（951 MB 包）
python src/ota/build_diag2.py            # Round 2（236 MB 包，三个入口）
python src/ota/verify_segments.py        # 分段 MD5 + 整包 MD5/SHA
python src/ota/run_ota2.py --ip 192.168.137.1
```

需要：

- 与设备匹配的官方差分包（`fw_4.8.6.img` / `fw_full_4.8.6.img`）；
- Windows 热点 + hosts 劫持（`src/ota/enable_ota_hosts.ps1`）；
- 至少 2 GB 空闲磁盘。

## 7. 常见坑

| 现象 | 原因 | 处理 |
|---|---|---|
| `insmod: invalid module format` | vermagic / 内核版本不一致 | 用同版本源码树重编 |
| `insmod: Operation not permitted` | 模块签名/安全策略 | 关 `MODULE_SIG`，查 dmesg |
| 相机启动即退出 | DPMS 为 Off | 先按键点亮屏幕 |
| 相机 9 秒后被 kill | 看门狗心跳缺失 | 用 `--shot` 或修心跳 |
| 720p 全黑 | `0x0084` 写序 / IQ 缺 LSC | 见 [06](06-720p60-sensor.md) |
| `mpp_init(ENC) = -1` | RKVENC 未注册 | 见 [07](07-rkvenc.md) |
| WiFi 起不来 | `wpa_supplicant` 不支持 `power_save` 字段 | 用 `iw ... set power_save off` |
| `.ps1` 乱码/语法错 | 编码不是 UTF-8 BOM | 用 `-Encoding utf8` 重写 |
| `wget` 拉不到 payload | 热点未就绪 / IP 不是 `192.168.137.1` | 先 `ipconfig` 确认 |

## 8. 目录与产物对照

| 源码 | 产物 | 部署位置 |
|---|---|---|
| `src/camera/camera.cpp` | `camera` | `/userdisk/cam/camera` |
| `src/camera/camserve.c` | `camserve` | `/userdisk/cam/camserve` |
| `src/camera/camwatch.c` | `camwatch` | `/userdisk/cam/camwatch` |
| `src/sensor/gc05a2_720p.c` | `gc05a2_720_renamed.ko` | `/userdisk/gc05a2build/` |
| `src/boot/dtb_venc.dts` | `dtb_venc.dtb` / FIT | 非活动 `boot` 槽 |
| kernel MPP | `rk_vcodec_dictpen.ko` | `/userdisk/gc05a2build/` |
| `src/ota/build_diag2.py` | `fw_4.8.6_diag2.img` + `ota_diag2.json` | PC 端 OTA 服务 |

---

返回 [README](../README.md)
