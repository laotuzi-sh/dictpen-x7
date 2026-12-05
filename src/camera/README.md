# 相机子系统

| 文件 | 作用 |
|---|---|
| `camera.cpp` | 单文件相机主程序：预览、拍照（JPEG/RAW/DNG）、录像、相册、触摸、看门狗 |
| `camera.sh` | 相机页外壳：暂停守护、杀 miniapp/CaptureFrame、起 3A、看门狗、退出恢复 |
| `camserve.c` | 8080 网页相册：列表、下载、删除、健康检查 |
| `camwatch.c` | 手势入口：监听输入设备，三击进入相机 |
| `boot.sh` | 开机拉起 `camserve` / `camwatch` |
| `cn_font.h` | 中文点阵字库（生成文件） |
| `stb_image_write.h` | JPEG 写出 |
| `drmtest.c` / `focusprobe.c` / `h264bench.c` / `snap5m.c` / `touchinfo.c` / `tapinject.c` | 显示、对焦、编码、5MP、触摸的独立探针 |
| `diag*.sh` / `bench*.sh` / `test_*.sh` | 现场诊断与压测脚本 |

## 快速用法

```sh
sh /userdisk/cam/camera.sh                 # 进入相机
sh /userdisk/cam/camera.sh --shot          # 拍照
sh /userdisk/cam/camera.sh --rec 10        # 录 10 秒
sh /userdisk/cam/camera.sh --rawdng        # 离线 DNG 自检
```

## 注意

- 预览节点 `/dev/video29`，RAW 节点 `/dev/video11`，两者**互斥**；
- 相册模式不写心跳，会被 `camera.sh` 的看门狗误杀（见 [docs/09](../../docs/09-bug-audit.md)）；
- `camserve` 的 `/delete` 没有鉴权，只应在可信网络使用；
- 构建方式见 [docs/BUILD.md](../../docs/BUILD.md)。
