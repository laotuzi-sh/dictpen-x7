# 09 · 缺陷审计（只读）

> 这是对当前自研层做的一次**只读**审计：不改源码、不编译、不部署、不操作设备。
> 行号会随版本变化，所以以函数名和逻辑为准；每条都给出触发条件与影响。

## 一、高优先级

| # | 问题 | 位置 | 触发与后果 |
|---|---|---|---|
| 1 | **看相册会被看门狗误杀** | `camera.cpp` 主循环只在 `g_mode==0` 写心跳；`camera.sh` 超过 8 秒 `kill -9` | 相册停留约 9–10 秒后强制退出，退出清理/视频停止/屏幕交接都执行不到 |
| 2 | **拍照/RAW/封装可能触发同样的误杀** | `capture_photo()` 同步做 AF、5MP 抓帧、JPEG、RAW、DNG | 慢速拍照可能留下残缺 RAW/DNG；正常长任务被当成死机 |
| 3 | **看门狗白名单不全** | `camera.sh` 只排除 `--shot/--rawdng/--selftest` | `--gallerytest/--canvasgrid/--panelshot` 本身不写心跳，会被强杀 |
| 4 | **网页相册无鉴权读取/删除** | `camserve.c`：`POST /delete`；绑定 `INADDR_ANY` | 同一 Wi-Fi 下任何终端可下载、删除全部照片/视频 |
| 5 | **相册页存储型 XSS** | `camserve.c`：文件名直接拼进 HTML 属性与 JS | 含引号/尖括号的文件名可破坏页面甚至注入脚本 |
| 6 | **"验证"脚本会改写唯一开机钩子** | `cam/verify.sh`：`sed -i` 修改 `/userdisk/skip_re/skip_login.sh` | 无备份、无结果校验，写坏会同时废掉 SSH/ADB/网络/相机 |
| 7 | **相机锁竞态 + PID 复用误判** | `camera.sh`：先检查再写 PID，非原子；只 `kill -0` 不核对进程身份 | 并发可起两个相机；残留锁遇到 PID 复用会永久拒绝启动 |
| 8 | **守护进程堆积（有日志实证）** | 一次退出后记录到 **14 个 `guardian_run`** | 可能重复拉起界面、争用 DRM/摄像头 |
| 9 | **SIGSTOP 守护可能永久残留** | `camera.sh` 暂停守护，恢复依赖 EXIT trap；`SIGKILL` 不执行 trap | 脚本被强杀后主界面/息屏管理可能起不来 |
| 10 | **ADB 安全与恢复策略可能同时失效** | `skip_login_final.sh`：2222 未占用时改用端口 53；某些路径只重绑 UDC 不重启 adbd | ADB 暴露到局域网 53，或 USB 已枚举但 adbd 无响应 |

## 二、相机 / 录像 / RAW

| 问题 | 影响 |
|---|---|
| 录像时间轴由平均帧数反推并夹到 5–60 fps | 严重降帧会加速，高于 60 fps 会变慢 |
| 异常录像恢复固定 `-framerate 30` | 可能把其他帧率/历史残留封装成错误速度 |
| 录像写入错误与剩余空间未检查 | 磁盘满/`fwrite` 失败仍累计字节，得到残缺视频 |
| 预览忽略 `V4L2_BUF_FLAG_ERROR`、`bytesused`、`sequence` | 坏帧直接上屏并写进成片 |
| `POLLERR` / `POLLHUP` 未处理 | ISP/输入异常时空转、CPU 占满；心跳还在更新，看门狗发现不了 |
| 拍照回滚失败被忽略 | 可能停在错误分辨率或未起流 |
| DRM 分辨率硬编码 480×960 | 实际 mode 变化时 `present()` 可能越界，触摸坐标错位 |
| 帧复制长度取所有 buffer 最大值 | 各 buffer 长度不同时可能越界读 |
| `packing_stats()` 按完整 `stride*h` 遍历 | 短帧（`bytesused` 小于理论值）会堆越界读 |
| 离线 RAW 输入缺少 stride 下界检查 | 畸形文件可跨行/越界读 |
| DNG IFD 标签顺序不规范 | 严格 TIFF/DNG 读取器可能警告/忽略预览 |
| 相册最多 300 项且照片优先 | 照片满 300 后视频不可见；截断前未按日期排序 |
| 单帧 MP4 导致 ffmpeg 反复重启 | 播放到 EOF 立即重启，高频 fork/exec |
| ffmpeg 解码/封装可能无限阻塞 | 阻塞管道 + 无超时 `waitpid`，异常文件触发看门狗 |
| `fork` 失败后仍 `waitpid(pid)` | `pid==-1` 会等任意子进程，误判结果或阻塞 |

## 三、脚本 / 诊断 / 辅助工具

- `cam/state.sh`：查找 `DictPen_*.log`，实际是 `YD_PEN_APP.log`；无匹配时 `tail -15` 会等 stdin。
- `skip_login_final.sh`：先判断 `/userdisk/diag/monwatch.sh` 可执行，再创建目录，首次部署可能不启动监控。
- `camera.sh`：固定注入 `--keepdisplay 8`，调用方传 `0`/`300` 会覆盖，屏幕交接被关或残留 5 分钟。
- `rig/monitor.sh`：CPU 频率文件为空时算术表达式报错并破坏 CSV；SSID 未转义，含逗号整行错列；轮转丢表头；状态文件损坏时增量统计停滞。
- `camserve.c`：404 写成 `404 Internal Server Error`；`HEAD /` 仍返回 body；URL 不剥离 query、不做百分号解码。
- `camwatch.c`：输入设备移除后不处理 HUP/ERR，可能忙等且手势永久失效。
- `focusprobe.c`：仍按编译期 640×480 与固定焦距范围扫描，协商更小时越界/结果失真。
- `h264bench.c/.cpp`：异常宽高可整数溢出/除零；中途失败仍按请求帧数算 FPS，结果虚高。
- `drmtest.c`：connector/CRTC 数量为 0 时直接访问 `[0]`，可能段错误。
- `rig/photoview.c`：文件路径拼进 `system()`，单引号可命令注入。
- `cam/diag12.sh`：硬编码 PID，复用后可能误杀无关进程。
- 多套 `netwatch.sh` / `skip_login.sh` / `boot.sh` 内容不同但目标路径相同，存在误部署/版本回退风险。

## 四、设备日志中实际观察到的异常

| 现象 | 证据 | 判断 |
|---|---|---|
| 连续拍照 CMA 耗竭 | `CmaFree` 232 KB → 8 KB → 0 KB，第 6 次只有开始没有完成 | 已观察到的资源异常，根因待定位 |
| RAW 模式切换竞争 | 5 轮中 4 轮 `raw S_FMT busy`，重试后成功 | 时序不稳定 |
| 原生 CaptureFrame 配置缺失 | 多份日志 `ERR: Failed to open /tmp/sensor.conf` | 与自研相机问题分开排查 |
| 录像吞吐波动 | 编码阶段 25–31 ms/帧，预览降到 20–22 fps | 串行软编管线没有余量 |

## 五、修复优先级建议

1. **P0**：看门狗心跳覆盖所有模式（相册/测试模式），或改成"按模式设超时"；
2. **P0**：`camserve` 加 token 鉴权、限制绑定到 `127.0.0.1` 或热点网段、转义文件名；
3. **P0**：`verify.sh` 改成"只读校验"，任何写钩子的操作先备份 + `sh -n` + 回滚；
4. **P1**：录像用真实 PTS；检查 `fwrite`/剩余空间；处理 `POLLERR`；
5. **P1**：相机锁改用 `flock` + PID+启动时间校验；
6. **P2**：`monitor.sh` 的转义、表头、状态机健壮性。

> 以上是**审计结论**，不代表已经修复。仓库里的代码是"当时的状态"，不是"修好的版本"。

---

下一篇：[10 · 备份与恢复](10-backup-restore.md)
