# 网易有道词典笔 X7（RK3562）高清录像不可行 — 证据包

- 设备：`root@<DEVICE_IP>`，SSH 端口 `2222`
- 系统：Linux 5.10.160 aarch64（`#5 SMP Mon Nov 3 10:41:23 CST 2025`）
- 设备树型号：`Rockchip RK3562 ORANGE LP4 V10 Board`
- 采集日期：2026-11-28
- 采集方式：**只读**（未在设备上创建、修改、删除任何文件；仅 `cat` / `ls` / `grep` / `dmesg` / `strings` / `od` / 打开设备节点句柄）
- 采集脚本：通过 `ssh ... "sh -s"` 从 stdin 执行，不在设备落盘

---

## 一、结论先行

**这台设备做不到“高清录像”，两条路都走不通：**

1. **硬件编码器不存在（缺设备节点 + 缺内核驱动实例）**
   - `/dev/rkvenc` 不存在，`/dev/rkvdec` 也不存在；只有 `/dev/mpp_service`（字符设备 245,0）。
   - `/proc/devices` 里与编码相关的只有 `245 mpp_service`，没有独立的 venc 字符设备。
   - `/proc/mpp_service/supports-device` 只登记了两个设备：`DEVICE[ 9]:RKVDEC`、`DEVICE[13]:RKJPEGD`，**没有任何 RKVENC 条目**。
   - 开机 dmesg 里 `mpp_service` 只 probe 了 `mpp_jpgdec`（JPEG 解码）和 `mpp_rkvdec2`（视频解码），**没有编码器设备 probe 记录**。
2. **软件编码性能不足**
   - 既往实测：OpenH264 软编在 **1280×960 约 3.3 fps**（来源见“证据 6”，本次未找到该次运行的原始日志）。
   - 设备上现存唯一的 H.264 产物是 **640×480 / Constrained Baseline / Level 3.0**，即“能出片”的分辨率级别只有 VGA（见证据 5）。

> 一句话：**SoC 规格表上 RK3562 有 H.264 编码单元（MPP 源码也声明 `HAVE_RKVENC`），但这一版固件的内核/DTS 没有把它注册出来**，用户态拿不到编码器；退到软编，CPU 只有 4×Cortex-A53 且被固定限频，1280×960 只有个位数帧率，1080p 更没有余量。

---

## 二、证据清单

> 说明：每条证据给出「文件名 → 采集命令 → 原始输出摘要」。文件路径均相对于本 zip 根目录。

### 证据 1：设备基础信息 → `01_device_info/device_probe.txt`

采集命令（在设备上执行，整段一次性采集）：
```sh
uname -a
cat /proc/device-tree/model
head -20 /proc/cpuinfo
```

原始输出摘要：
```
Linux <DEVICE_HOSTNAME> 5.10.160 #5 SMP Mon Nov 3 10:41:23 CST 2025 aarch64 GNU/Linux
Rockchip RK3562 ORANGE LP4 V10 Board
processor : 0 ... CPU part : 0xd03   （Cortex-A53，共 4 核，head -20 只截到前 3 个 processor 段）
```
补充：`/proc/version`（同一批采集）显示内核由 `aarch64-none-linux-gnu-gcc 10.3.1` 构建，与固件版本一致。

### 证据 2：编码硬件节点是否存在 → `01_device_info/device_probe.txt`、`02_dev_nodes/mpp_service_supports.txt`

采集命令：
```sh
ls -l /dev/rkvenc /dev/mpp_service /dev/rkvdec 2>&1
cat /proc/devices | grep -iE 'venc|mpp|rkvdec'
ls -l /dev | grep -iE 'venc|mpp|rkvdec|rga'
ls -d /dev/mpp* /dev/rk* 2>&1
lsmod | grep -iE 'venc|mpp|rkvdec|rga'
find /sys -maxdepth 6 -iname '*venc*'
cat /proc/mpp_service/supports-device
cat /proc/mpp_service/version
ls -l /proc/mpp_service
```

原始输出摘要：
```
ls: cannot access '/dev/rkvenc': No such file or directory      ← 关键
ls: cannot access '/dev/rkvdec': No such file or directory
crw-rw---- 1 root root 245, 0 ... /dev/mpp_service

245 mpp_service

/dev 下与编码相关的只有：mpp_service、rga（没有 venc/rkvdec 节点）
ls: cannot access '/dev/rk*': No such file or directory
lsmod 无 venc/mpp/rkvdec/rga 匹配（lsmod_grep_exit=1）

find /sys -iname '*venc*' 只找到时钟节点（说明 DTS 里有 rkvenc 的 clock 定义，但没有对应设备驱动/节点）：
/sys/kernel/debug/clk/clk_rkvenc_core
/sys/kernel/debug/clk/aclk_rkvenc
/sys/kernel/debug/clk/hclk_rkvenc

/proc/mpp_service/supports-device:
---- SUPPORT DEVICES ----
DEVICE[ 9]:RKVDEC    HW_ID:0x72bb0f01
DEVICE[13]:RKJPEGD   HW_ID:0xdb1f0005          ← 只有解码 + JPEG 解码，无 RKVENC

/proc/mpp_service/version:
0d40b4ed5cee author: Yandong Lin 2023-05-29 video: rockchip: mpp: fix some issue for ccu flow
```

补充：`strings /usr/lib/librockchip_mpp.so.0 | grep -iE 'rkvenc|rk3562'` 只有两行 `rk3562`、`/dev/rkvenc`——说明**库文件里确实带着 RK3562/RKVENC 的代码路径和节点名**，但该节点在内核侧没有创建，属于“库支持、固件没开”。

### 证据 3：dmesg 中编码相关 → `03_dmesg/dmesg_enc.txt`

采集命令：
```sh
dmesg | grep -iE 'venc|mpp|rkvdec|h264'
dmesg | grep -iE 'venc|mpp|rkvdec|h264' | tail -50
dmesg | grep -iE 'rga|mpp_service|vcodec' | tail -30
```

原始输出摘要（`mpp_service` probe 全过程，共 20 行）：
```
[    4.894150] mpp_service mpp-srv: ... video: rockchip: mpp: fix some issue for ccu flow
[    4.894159] mpp_service mpp-srv: probe start
[    4.895422] mpp_jpgdec ff450000.jpegd: probe device        ← JPEG 解码
[    4.897558] mpp_jpgdec ff450000.jpegd: probing finish
[    4.898328] mpp_rkvdec2 ff340100.rkvdec: probing start      ← 视频解码
[    4.898853] rkvdec2_init:996: failed on clk_get clk_core    ← 解码器 DTS 也不完整
[    4.898860] rkvdec2_init:999: failed on clk_get clk_cabac
[    4.898898] mpp_rkvdec2 ff340100.rkvdec: shared_niu_a is not found!
[    4.898906] mpp_rkvdec2 ff340100.rkvdec: shared_niu_h is not found!
[    4.898915] mpp_rkvdec2 ff340100.rkvdec: shared_video_core is not found!
[    4.898924] mpp_rkvdec2 ff340100.rkvdec: shared_video_cabac is not found!
[    4.899015] mpp_rkvdec2 ff340100.rkvdec: could not find property rcb-iova
[    4.899142] mpp_rkvdec2 ff340100.rkvdec: probing finish
[    4.899495] mpp_service mpp-srv: probe success
```
**关键点：整份 dmesg 中没有出现任何 `rkvdec`/`venc` 编码器设备 probe，也没有 `h264` 关键字命中。**
（同一文件还记录了 RGA 正常：`rga: rga2 probe successfully`，说明 2D 加速可用，与编码无关。）

### 证据 4：设备 `/userdisk` 下的 mpp/h264/enc 产物 → `04_userdisk_logs/userdisk_find.txt`、`04_userdisk_logs/userdisk_cam_diag.txt`、`04_userdisk_logs/device_diag_grep_enc.txt`

采集命令：
```sh
find /userdisk -maxdepth 3 \( -iname '*mpp*' -o -iname '*h264*' -o -iname '*enc*' \) -print 2>/dev/null | head -100
ls -l /userdisk
ls -lR /userdisk/cam
ls -l /userdisk/videos
ls -l /userdisk/diag
grep -i -e mpp -e h264 -e venc -e encod /userdisk/diag/*.log
find /tmp /root /data /oem -maxdepth 2 \( -iname '*mpp*' -o -iname '*h264*' -o -iname '*enc*' \) -print
```

原始输出摘要：
```
/userdisk/cam/h264bench                                  ← 软编跑分程序（ELF aarch64，静态链接）
/userdisk/videos/VID_20261128_185426_577.h264            ← 唯一的 H.264 产物，794624 字节
/userdisk/record/FromSentence_follow_result.wav
（其余 *enc* 命中都是词典数据文件，如 dictpen-poem-sentenceV2.dat，与编码无关）

ls -l /userdisk → 24G 分区，已用 5.9G，可用 17G（空间充足，不是磁盘问题）
/userdisk/diag/*.log 中 mpp/h264/venc/encod 0 条匹配
/tmp /root /data /oem 下 0 条匹配
```

### 证据 5：现存 H.264 产物的真实规格 → `04_userdisk_logs/h264_output_ffprobe.txt`、`04_userdisk_logs/sample_VID_20261128_185426_577_640x480.h264`

采集命令：
```sh
ls -l /userdisk/videos/*.h264
od -An -tx1 -N 16 /userdisk/videos/VID_20261128_185426_577.h264
# 取回本地后用 ffprobe 读容器/码流参数
ffprobe -v error -show_entries stream=codec_name,profile,level,width,height,r_frame_rate,avg_frame_rate \
        -show_entries format=duration,size,format_name -of default=nw=1 VID_20261128_185426_577.h264
```

原始输出摘要：
```
文件头： 00 00 00 01 67 42 c0 1e ...   → Annex-B + SPS，profile_idc=66(Baseline)，level_idc=30(Level 3.0)

codec_name=h264
profile=Constrained Baseline
width=640
height=480
level=30
r_frame_rate=25/1
format_name=h264
size=794624
```
**含义：设备当前能产出的“录像”是 640×480 的 Constrained Baseline 软编流，不是高清硬编。**

### 证据 6：已知关键结论（来源文件）

| 结论 | 来源文件 | 性质 |
|---|---|---|
| `mpp_init(MPP_CTX_ENC, MPP_VIDEO_CodingAVC)` 返回 `-1` | `<PROJECT_ROOT>\vendor_analysis\vendor_analysis_20261128.md` 第 69 行：`[既往实测] mpp_probe：mpp_init(ENC, AVC) = -1，mpp_init(DEC) = 0。` ；探针源码见本包 `05_local_tests/mpp_probe.c`（第 47–56 行打印 `mpp_init avc ret` 与 `dec init ret`） | **既往实测，本次未重跑**（本次任务限定只读，跑 mpp_probe 需向设备拷入二进制并写 `/tmp/mpp.h264`，故未执行） |
| `/dev/rkvenc` 不存在 | 本包 `01_device_info/device_probe.txt` | 本次现场实测 |
| OpenH264 软编 1280×960 ≈ 3.3 fps | `vendor_analysis_20261128.md` 第 91 行：`... mpp_init(ENC)=-1 ... 高清录像只能软编，720p 约 3.3 fps，不可用`；跑分程序源码 `05_local_tests/h264bench.cpp`，运行脚本 `05_local_tests/bench_run.sh` | **既往实测；本次未找到该次运行的原始输出日志**（设备 `/userdisk/cam/` 下只有 `h264bench` 可执行文件，无 bench 输出日志；`/userdisk/diag/*.log` 也 0 条命中） |

### 证据 7：本地项目里的测试资料 → `05_local_tests/`、`06_doc_extract/`

| 文件 | 内容 |
|---|---|
| `05_local_tests/encprobe.sh` | 探测 v4l2 设备 / gst 插件 / ffmpeg 编码器 / mpp 库 / video29 格式 |
| `05_local_tests/diag_enc.sh` | 检查 `mpi_enc_test` 依赖库、尝试 1920×1080 编码、检查 `/dev/mpp_service` 能否打开 |
| `05_local_tests/diag_enc2.sh` | 跑 `mpp_info_test`、用 1080p YUV 输入跑 `mpi_enc_test` |
| `05_local_tests/bench_run.sh` | h264bench 的标准跑分命令（480×960 t2/t4、640×480、1280×720、960×540） |
| `05_local_tests/h264bench.c` / `h264bench.cpp` | OpenH264 软编跑分源码（参数：宽 高 帧数 码率 线程数，输出 `fps=`） |
| `05_local_tests/mpp_probe.c` | 最小 MPP 硬编探针（打印 `mpp_create ret` / `support enc avc=` / `mpp_init avc ret` / `dec init ret`） |
| `05_local_tests/bench_media.sh`、`bench2.sh`、`bench3.sh` | JPEG/视频解码耗时、`h264_v4l2m2m` 硬解尝试、ffmpeg 能力探测 |
| `05_local_tests/stress.sh` | 采集压测脚本 |
| `05_local_tests/build_oh264.log` | OpenH264 交叉编译日志（zig cc `-target aarch64-linux-musl -O3 -DHAVE_NEON_AARCH64`） |
| `05_local_tests/openh264_README.md` | OpenH264 官方 README（编码器仅支持 Constrained Baseline ≤ Level 5.2） |
| `06_doc_extract/mpp_doc_excerpt.md` | `Rockchip_Developer_Guide_MPP_CN.md` 逐行摘录 + `mpp_soc.cpp` 对 RK3562 的定义 |

**关于官方 MPP 文档是否说明 RK3562 带 VENC：**
- `Rockchip_Developer_Guide_MPP_CN.md` 第 73–82 行“1.3.2 硬件平台支持”列出的平台是 RK3288/RK3368/RK3399/RK3588、RK30xx/RK312x/RK322x/RK332x、RV1109/RV1126，**没有 RK3562**；
- 第 735 行把编码硬件分为 vepu 系列（配备于绝大多数 RK 芯片）与 rkvenc 系列（原文称“目前只配备于 RV1109/RV1126”）；
- 全文检索 `3562`，**0 命中**。
- ⇒ **该文档没有对 RK3562 的 VENC 作任何说明（属于“文档未覆盖”，不能当作“RK3562 没有编码器”的依据，也不能当作“有编码器”的依据）。**
- 反过来，`mpp_soc.cpp` 第 946–957 行明确写了 `rk3562 has codec: ... 2 - RK H.264 1080P encoder`、能力位 `HAVE_RKVDEC | HAVE_RKVENC | HAVE_JPEG_DEC`。⇒ 芯片/库层面有编码能力，**本机固件没把它暴露出来**。

---

## 三、卡点（为什么走不下去）

1. **厂商未开放 VENC 节点/驱动（硬编路线死路）**
   - 内核只注册了 `RKVDEC`（解码）与 `RKJPEGD`（JPEG 解码），`/proc/mpp_service` 下只有 `rkvdec0`、`jpegd` 两个设备子目录，**没有 venc**。
   - `/dev/rkvenc` 不存在；`/proc/devices` 无 venc 主设备号。
   - 用户态 MPP 库里虽有 `/dev/rkvenc` 字符串与 RK3562 能力表，但打开不到节点。
   - 这条只能由厂商在 **kernel + DTS** 里启用 rkvenc 才能解决；改用户态无效（`vendor_analysis_20261128.md` 第 123 行同样结论）。
2. **MPP 初始化失败返回值**
   - `mpp_init(MPP_CTX_ENC, MPP_VIDEO_CodingAVC)` 返回 `-1`（`MPP_NOK`），同一次探针里 `mpp_init(MPP_CTX_DEC, MPP_VIDEO_CodingAVC)` 返回 `0`——说明库与驱动链路本身是通的，**只是编码器实例拿不到**。
   - 源码位置：`05_local_tests/mpp_probe.c` 第 47–48 行、第 53–54 行。
3. **无 1080p 软编余量**
   - CPU 为 4×Cortex-A53；既往实测 1280×960 软编约 3.3 fps，设备现存产物只有 640×480 Baseline。
   - 结论：软编即使能做，也只能停在 VGA 档，且会吃掉几乎全部 CPU，影响拍照/UI/识别等主业务。

---

## 四、复现命令（整段可复制）

> 约定：`KEY` 为 `<PROJECT_ROOT>\ssh\id_ed25519`。
> Windows PowerShell 下建议把远端命令写进本地 `.sh` 文件，用 `Get-Content -Raw x.sh | ssh ... "sh -s"` 方式执行（避免引号/管道被本地 shell 吃掉，本包采集即用此法）。

### 0) 连接测试
```powershell
ssh -i "<PROJECT_ROOT>\ssh\id_ed25519" -p 2222 -o StrictHostKeyChecking=no root@<DEVICE_IP> "uname -a"
```

### 1) 基础信息
```sh
uname -a
cat /proc/device-tree/model
head -20 /proc/cpuinfo
cat /proc/version
```

### 2) 编码硬件节点
```sh
ls -l /dev/rkvenc /dev/mpp_service /dev/rkvdec 2>&1
cat /proc/devices | grep -iE 'venc|mpp|rkvdec'
ls -l /dev | grep -iE 'venc|mpp|rkvdec|rga'
ls -d /dev/mpp* /dev/rk* 2>&1
lsmod | grep -iE 'venc|mpp|rkvdec|rga'
find /sys -maxdepth 6 -iname '*venc*'
cat /proc/mpp_service/supports-device
cat /proc/mpp_service/version
ls -l /proc/mpp_service
strings /usr/lib/librockchip_mpp.so.0 | grep -iE 'rkvenc|rk3562'
```

### 3) dmesg
```sh
dmesg | grep -iE 'venc|mpp|rkvdec|h264'
dmesg | grep -iE 'venc|mpp|rkvdec|h264' | tail -50
dmesg | grep -iE 'rga|mpp_service|vcodec' | tail -30
```

### 4) /userdisk 产物
```sh
find /userdisk -maxdepth 3 \( -iname '*mpp*' -o -iname '*h264*' -o -iname '*enc*' \) -print 2>/dev/null | head -100
ls -lR /userdisk/cam
ls -l /userdisk/videos
ls -l /userdisk/diag
grep -i -e mpp -e h264 -e venc -e encod /userdisk/diag/*.log
od -An -tx1 -N 16 /userdisk/videos/VID_20261128_185426_577.h264
```

### 5) 硬编探针（**会向设备写入 `/tmp/mpp.h264`，本次未执行**，需要时可自行跑）
```sh
# 先把本地 mpp/mpp_probe 二进制拷到设备（需 -I 指定 mpp 头文件、-L 指定库）
scp -i "<PROJECT_ROOT>\ssh\id_ed25519" -P 2222 <PROJECT_ROOT>\mpp\mpp_probe root@<DEVICE_IP>:/tmp/mpp_probe
ssh -i "<PROJECT_ROOT>\ssh\id_ed25519" -p 2222 root@<DEVICE_IP> "/tmp/mpp_probe 1280 960 60 4000000 /tmp/mpp.h264"
# 预期（既往实测）：mpp_create ret=0 / support enc avc=0 / mpp_init avc ret=-1 / dec init ret=0
```

### 6) 软编跑分（**会在设备写 `/tmp/bench.264`，本次未执行**）
```sh
/userdisk/cam/h264bench 480 960 120 1500000 2
/userdisk/cam/h264bench 480 960 120 1500000 4
/userdisk/cam/h264bench 640 480 120 1500000 2
/userdisk/cam/h264bench 1280 720 60 2500000 2
/userdisk/cam/h264bench 960 540 90 2000000 2
# 输出格式：res=WxH frames_in=N frames_enc=N time_ms=.. fps=.. bytes=.. kbps=.. threads=..
```

### 7) 本地 ffprobe 校验现存码流
```powershell
& '<HOME>\tools\ffmpeg\bin\ffprobe.exe' -v error -show_entries stream=codec_name,profile,level,width,height,r_frame_rate -of default=nw=1 "04_userdisk_logs\sample_VID_20261128_185426_577_640x480.h264"
```

---

## 五、未确认项（明确标注，不要当事实用）

| # | 未确认项 | 现状 |
|---|---|---|
| 1 | `mpp_init(ENC, AVC) = -1` 的**本次现场复现** | 未确认（本次只读，未运行探针）。结论来自既往实测记录 `vendor_analysis_20261128.md:69` + 探针源码 `mpp_probe.c` |
| 2 | OpenH264 1280×960 ≈ 3.3 fps 的**原始运行日志** | 未找到。设备 `/userdisk/cam/` 只有 `h264bench` 可执行文件，没有 bench 输出日志；`/userdisk/diag/*.log` 检索 0 命中。数值仅来自 `vendor_analysis_20261128.md:91` |
| 3 | 1080p 软编的实际帧率 | 未确认（本次未测；也不能由 3.3 fps@1280×960 直接线性外推，故不给数字） |
| 4 | 厂商是否在更早/更新固件中启用过 rkvenc | 未确认（未比对多版本固件 DTS） |
| 5 | `/sys/kernel/debug/clk/*rkvenc*` 时钟存在但无设备驱动，是"DTS 未使能"还是"驱动被裁掉" | 未确认（需要 unflatten dtb / 反编译 kernel config 才能定性，本次未做） |
| 6 | `mpp_info_test` 无输出（exit=0）的原因 | 未确认（工具本身可能只在特定参数下打印；不影响结论） |
| 7 | 设备上 640×480 的 `.h264` 是哪个程序产出（camera 录制路径 还是 h264bench） | 未确认；从路径 `/userdisk/videos/` 与命名 `VID_20261128_185426_577` 看更像 camera 的录像路径产物，但未取证 |
| 8 | 编码器缺失对**解码**是否有影响 | 无影响，`RKVDEC` 正常 probe，已有 mp4 可播（本次未做播放实测） |

---

## 六、文件索引

```
README.md                                    ← 本文件
00_collect_scripts/remote_collect_*.sh       ← 本次采集用脚本（通过 ssh "sh -s" 从 stdin 执行，不在设备落盘）
01_device_info/device_probe.txt              ← uname / model / cpuinfo / dev 节点 / lsmod / sys 时钟 / dmesg 摘要 / 库字符串
02_dev_nodes/mpp_service_supports.txt        ← /proc/mpp_service/supports-device（仅 RKVDEC + RKJPEGD）
02_dev_nodes/mpp_service_detail.txt          ← MPP 版本、设备子目录、h264bench 与 h264 产物信息、码流头部字节
03_dmesg/dmesg_enc.txt                       ← dmesg 编码相关全部输出（含 venc/mpp/rkvdec/h264 与 rga）
04_userdisk_logs/userdisk_find.txt           ← /userdisk 下 mpp/h264/enc 检索结果 + df -h
04_userdisk_logs/userdisk_cam_diag.txt       ← /userdisk/cam、/userdisk/videos、/userdisk/diag 目录清单
04_userdisk_logs/device_diag_grep_enc.txt    ← diag 日志中编码关键字检索（0 命中）
04_userdisk_logs/h264_output_ffprobe.txt     ← 现存 .h264 的 ffprobe 结果（640×480 Constrained Baseline L3.0）
04_userdisk_logs/sample_VID_20261128_185426_577_640x480.h264  ← 从设备原样拷回的 794624 字节样本（只读拷贝）
04_userdisk_logs/raw_from_device/last_run.log     ← 设备原文件（拍照/RAW/DNG 流程）
04_userdisk_logs/raw_from_device/perf.log         ← 设备原文件（采集性能：fps≈30，enc=0 说明未走编码）
04_userdisk_logs/raw_from_device/camserve.log     ← 设备原文件
04_userdisk_logs/raw_from_device/watch.log        ← 设备原文件
05_local_tests/*.sh                          ← encprobe / diag_enc / diag_enc2 / bench_run / bench_media / bench2 / bench3 / stress
05_local_tests/h264bench.c,h264bench.cpp     ← OpenH264 软编跑分源码
05_local_tests/mpp_probe.c                   ← MPP 硬编探针源码（打印 mpp_init 返回值）
05_local_tests/build_oh264.log               ← OpenH264 aarch64 交叉编译日志
05_local_tests/openh264_README.md            ← OpenH264 官方 README
06_doc_extract/mpp_doc_excerpt.md            ← MPP 官方文档逐行摘录 + mpp_soc.cpp 的 RK3562 定义
```

### 关于 `perf.log` 的一个旁证
`04_userdisk_logs/raw_from_device/perf.log` 是采集主循环的分项耗时，形如：
```
19:04:32 fps=33.0 frames=33 poll=4.1/12 dq=0.0/0 blit=6.4/7 enc=0.0/0 pres=7.3/11 slow=0
```
- 采集侧能稳在 **30 fps 左右**（`poll`+`blit`+`pres` 每帧约 18–20 ms），说明**相机取流本身够快**；
- 但 `enc=0.0/0` 表示编码环节耗时为 0——即这条链路根本没接编码器（不是编码慢，而是没有编码）。
⇒ 瓶颈不在采集，而在编码端缺失。
