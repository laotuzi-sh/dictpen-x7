# 04 · 自研相机系统

> 目标：不依赖原厂相机 App，直接用 DRM + V4L2 写一个能预览、拍照、录像、看相册的相机页，并把它接到设备的开机链上。

## 1. 为什么不用原厂相机

原厂的相机页由 `miniapp` + `CaptureFrame` + 闭源 JQuick/Falcon 框架驱动，扩展性差，且实测出现过 SIGSEGV。自研相机的做法是：

- 进入相机页时**暂停**（`SIGSTOP`）原厂守护进程，退出时恢复（`SIGCONT`），不杀死重建；
- 直接接管 DRM 屏幕与 V4L2 节点；
- 退出后把屏幕交还主界面，避免触摸驱动挂起。

## 2. 显示布局

屏幕物理是 960×266 的横屏面板，但相机页按 480×960 竖屏使用（旋转 90/270）：

```text
逻辑画布 960 × 480
┌──────────────────────────┬──────────┐
│                          │          │
│   预览 / 照片 / 相册      │ 右侧面板  │
│   640 × 480              │ 320 × 480 │
│                          │ 按钮/信息 │
└──────────────────────────┴──────────┘
        ↓ 旋转 90/270
物理面板 480 × 960
```

实现：DRM dumb buffer + `mmap`，按 pitch 逐行写，旋转时按 90/270 的坐标映射。`--imgrot` 可覆盖默认旋转。

## 3. 相机链路

```text
GC05A2 (I2C 2-0037, CSI2 2-lane)
  → rockchip-csi2-dphy3
  → rkcif-mipi-lvds2
      ├─ /dev/video11  stream_cif_mipi_id0   RAW Bayer (BA10)
      └─ rkisp-vir1 → /dev/video29  rkisp_mainpath  NV12 / UYVY
```

| 用途 | 节点 | 格式 | 分辨率 |
|---|---|---|---|
| 预览 | `/dev/video29` | NV12 | 640×480 |
| 拍照（ISP） | `/dev/video29` | NV12 | 2592×1944 |
| 拍照（RAW） | `/dev/video11` | BA10 | 2592×1944 |
| 录像采集 | `/dev/video29` | NV12 → I420 | 640×480 |

注意：`video11` 与 `video29` **互斥**。拍 RAW 必须先停 ISP 流、切到 rkcif、抓完再切回，这也是"拍照慢"和"RAW 切换 busy"的来源。

## 4. 功能

### 4.1 拍照

```text
5MP 抓帧 → NV12 → RGB(180°) → JPEG(q92)
                            → BA10 解包 → .raw
                            → DNG 封装 → .dng
                            → 元数据    → .json
```

一次拍照输出四件套（同名）：

```text
IMG_YYYYMMDD_HHMMSS_mmm.jpg
IMG_YYYYMMDD_HHMMSS_mmm.raw
IMG_YYYYMMDD_HHMMSS_mmm.dng
IMG_YYYYMMDD_HHMMSS_mmm.json
```

### 4.2 录像

```text
video29 NV12 640×480 → I420(180°) → OpenH264 → .h264 → ffmpeg 封装 .mp4
                                   ↘ （可选）MPP 硬编分支
```

- 软件编码：OpenH264，参数 30 fps；
- 硬编分支：`HAVE_MPP` 编译开关，接入 `rk_mpi`（需要先恢复 RKVENC，见 [07](07-rkvenc.md)）；
- 封装：`ffmpeg` 子进程，`-framerate` 按实际帧数/时长反推，并夹到 5–60。

### 4.3 相册

- 照片：`ffmpeg` 解一帧 640×480 显示；
- 视频：`ffmpeg -re` 管道逐帧播放；
- 左右翻页，最多装载 300 项（**照片优先**，视频超过 300 张后不可见）。

### 4.4 网页导出

`camserve` 在 8080 端口提供：

| 路由 | 作用 |
|---|---|
| `GET /` | 相册页（HTML） |
| `GET /f/<name>` | 下载照片/视频 |
| `POST /delete` | 删除文件 |
| `GET /health` | 健康检查 |

⚠️ 已知问题：`camserve` 绑定 `INADDR_ANY`，`/delete` **没有鉴权**，同一 Wi-Fi 下任何人都能下载/删除照片；文件名直接拼进 HTML，存在存储型 XSS。详见 [09](09-bug-audit.md)。

### 4.5 手势入口

`camwatch` 监听输入设备，默认**三击主页键**进入相机（注释里写的"双击电源"并未实现）。`dbl_ms` 参数没有真正参与判断。

## 5. 生命周期与看门狗

`camera.sh` 是相机页的"外壳"：

```text
1. 检查 DPMS，息屏时拒绝启动
2. 拉满背光
3. 暂停守护进程（SIGSTOP），记录 PID
4. 杀掉 miniapp / CaptureFrame（最多重试 6 次）
5. 需要时启动 rkaiq_3A_server
6. 运行 camera，后台看门狗每 2 秒检查心跳文件
7. 退出时恢复守护进程、删除锁、交还屏幕
```

心跳协议：

- `camera` 在主循环写 `/userdisk/cam/camera.hb`（epoch 秒）；
- `camera.sh` 每 2 秒检查，超过 8 秒未更新就 `kill -9`；
- `--shot` / `--rawdng` / `--selftest` 被排除（这些是长任务）。

**坑**：相册模式（`g_mode == 1`）不写心跳，停留约 9–10 秒就会被误杀；`--gallerytest` / `--canvasgrid` / `--panelshot` 也不在白名单里。这是当前最需要修的缺陷之一。

## 6. 构建

`camera.cpp` 是一个单文件程序，依赖：

| 依赖 | 用途 | 来源 |
|---|---|---|
| OpenH264 | 软编 | 上游 / 设备 SDK |
| Rockchip MPP | 硬编（可选） | 设备 SDK |
| `stb_image_write.h` | JPEG 写 | 仓库内 |
| `cn_font.h` | 中文点阵字库 | 仓库内（由 `gen_cn_font.ps1` 生成） |
| libdrm / linux headers | 显示与 V4L2 | 工具链 sysroot |

编译开关：`-DHAVE_MPP` 启用硬编分支；不定义则只走 OpenH264。

作者环境使用 aarch64 交叉工具链 / 设备端 gcc，具体链接参数随 SDK 不同，见 [BUILD.md](BUILD.md)。

## 7. 已知限制

- 录像时间轴由平均帧数反推，严重掉帧会加速；
- 拍照与 RAW 互斥，切换有 `S_FIT busy`；
- 相册 300 项上限、照片优先；
- `ffmpeg` 阻塞管道 + 无超时 `waitpid`，异常文件可能卡住；
- CMA 只有 128 MB，连续拍照会耗尽（实测 `CmaFree` 从 232 KB → 0）。

---

下一篇：[05 · RAW 与 DNG](05-raw-dng.md)
