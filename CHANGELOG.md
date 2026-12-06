# 更新记录

## 2026-12-06 · 第二批补齐（USB 存储 / ABI 方法论 / 诊断与取证）

补齐首次开源遗漏的材料，并收录 12-05 ~ 12-06 的新成果。所有新增内容已脱敏。

- **内核模块 ABI 对齐**（新增）：`src/abi/` —— 探针模块（`lp.c`、`offp.c`、`inodep*.c`、`sbp.c`）、
  内核反汇编取证（`dis_fl.txt`、`dis_load.txt`）、厂商 `.config` 与 `module.h` 对比、逐次构建脚本；
  方法论见 [docs/12](docs/12-kernel-module-abi.md)
- **USB 主机存储**（新增）：11 个存储模块对齐重编后全部装载成功，`mkfs.vfat` + 挂载 + 8 MB 读写正常；
  `umount` 仍 panic（如实记录）→ [docs/11](docs/11-usb-storage.md)、[reports/usb-storage-progress.md](reports/usb-storage-progress.md)
- **相机源码更新**：`camera.cpp` 更新到最新版（+121 行，720p 录像分支与录后回归修复）
- **诊断工具**（新增）：`src/diag/` —— IQ 对比（`iq_diff.py`、`iq_lsc_diff.py`）、OOM/pstore 分析
  （`corelib.py`、`coremod.py`、`corepeek.py`、`darkstat.py`）、性能采样（`mon.csv`、`app_stats.csv`）、
  720p 回归脚本与日志（`src/diag/720p/`）
- **厂商 IQ 标定数据**（新增）：`src/vendor/` —— 5 份 IQ 参数（原始 / 调优 / 720p LSC / 无 LSC）、
  WiFi 频段试验脚本
- **取证材料**（新增）：`evidence/hd-20261128/`（设备信息、dev 节点、dmesg、探测源码）、
  `evidence/kernel-logs/`、`evidence/pstore/`、`evidence/wifi-20261128/`
- **完整逆向报告**（新增）：`reports/reverse-report/`（HTML，图表走 CDN）
- **外部参考资料**（新增）：`docs/external/adb-access-vendor-method.md`（社区教程，保留原作者署名）
- **零散源码补齐**：`rawstress.c/.sh`、`rig/t.c`、`sensor/fetch*.py`、`boot/print_range.py`、
  `scan_tail.py`、`scan_uboot.py`、`hooks/ssh/addkey.sh`
- **成稿手册（新增）**：`docs/manuals/` 4 份 docx（Root 与相机实操手册、Root 持久化说明、
  相册方案、OTA/root 资料整理）+ 生成脚本 `src/docs-tools/`，docx 内文已就地脱敏
- **相册源码补齐**：`album.c`、`boot_album.sh`、`deploy_album.sh`、`skip_login_full.txt`
- **相机日志补齐**：`evidence/camera-logs/`（压测、抓帧、切机、弱网日志）

### 本轮仍未包含

- 固件 / 整机镜像 / 分区备份、`third_party/`、`mpp/`、`openh264/`、内核源码树、`.ko` / `.dtb`
- WiFi 扫描结果（含邻居 AP 的 BSSID/SSID）、`wpa_supplicant.conf`、口令字典
- **`umount` 崩溃的最终修复**（问题仍开放）

## 2026-12-05 · 首次开源

收录此前一个多月的全部可公开成果：

- **固件 / OTA**：RKFW/RKAF 解析、HDIFF19 差分识别、明文 `checkVersion` 协议、伪造元数据、`install.img` 原地改包、两轮诊断注入设计、安全阀 `exit 1`
- **访问**：ADB 全局鉴权机制、免密标记、S99 开机钩子、sshd 2222、网络优化
- **相机**：自研 960×480/480×960 相机页、5MP 拍照、录像、相册、网页导出、手势入口、看门狗
- **RAW / DNG**：BA10 2592×1944、stride 3328、GRBG、JPEG+RAW+DNG+JSON 四件套
- **720p60**：GC05A2 720p 模式、全黑根因（`0x0084` 写序）、IQ LSC 补丁、并排驱动加载
- **RKVENC**：DTB 节点、`rk_vcodec.ko` 重编、`mpp_rkvenc2` probe、camera MPP 分支
- **报告**：vendor 分析、高清录像证据包、720p 调试、OTA 交接说明、缺陷审计
- **证据**：5 份设备端日志（已脱敏）

### 已知未完成

- 720p60 修复后 **ISP 出图复测**
- OTA Round 2 **真机执行**
- RKVENC **端到端帧率实测**
- 看门狗误杀、`camserve` 鉴权/XSS 等 P0 缺陷**未修**
