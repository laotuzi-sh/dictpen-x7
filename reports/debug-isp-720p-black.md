# Debug: 720p 模式下 ISP(/dev/video29) 全黑

- Session ID: `isp-720p-black`
- 设备: root@<DEVICE_IP>:2222 (RK3562, kernel 5.10.160)
- PROJECT_ROOT: `<PROJECT_ROOT>`
- DEBUG_EVIDENCE_DIR: `<HOME>\AppData\Local\Temp\trae-debug-isp-720p-black`
- 证据日志: `<HOME>\AppData\Local\Temp\trae-debug-isp-720p-black\trae-debug-log-isp-720p-black.ndjson`

## 症状

- 2592x1944 模式: `/dev/video29` 正常（单帧 Y 均值 45~70，原厂 102）。
- 1280x720 模式: `/dev/video29` 抓帧全平面 Y min=max=avg=0；AE 读回 exposure≈186, gain=1024。
- 720p RAW(video11) 可出流 60fps，说明 sensor→dphy→csi2→rkcif 前端正常。

## 可证伪假设

- H1: ISP readback 输入链路（rkcif-mipi-lvds2 pad0 / rkisp-isp-subdev pad0）格式未真正切到 1280x720，ISP 读到错误缓冲 → 黑。
- H2: rkaiq/AIQ 不支持 gc05a2 的 720p sensor mode，未下发 ISP 参数（AE 读回可能是切换前残留/默认值）→ ISP 输出黑。
- H3: sensor 720p 模式的 Bayer 打包/位深与 rkcif/ISP 解析不一致 → 黑。
- H4: sensor S_FMT 实际失败(EINVAL)，sensor 仍在 2592，下游按 720p 配置 → 黑。
- H5: ISP mainpath 在 720p 输入/输出组合下有驱动限制（无缩放/裁切约束）→ 黑。

## 证据记录

### E1 720p 输出能力（2592 sensor → video29 1280x720, 3A 运行）
- YAVG=132.836 YMIN=28 YMAX=255（p0_720out_2592.raw）
- 结论：ISP 720p 输出链路本身正常，H5 排除。

### E2 停 3A 后行为
- 2592 与 720p 下停 3A 后 video29 均无帧（cap_rc=124 超时）。
- 结论：该 readback 通路必须由 rkaiq 驱动，停 3A 的对比不能用于判断 ISP。

### E3 720p 切换 + 3A
- media1/media3 各格式设置 rc=0；仅 `rockchip-mipi-csi2:1` 返回 EINVAL（2592 同样 EINVAL，判定为常态，不影响）。
- ISP pad0 回读: fmt 1280x720, crop.bounds 1280x720；rkcif pad0: 1280x720；video11: 1280x720 BA10 stride 1792。
- 起 3A 后: exposure=186, gain=1024；抓 5 帧 Y 全平面 min=max=avg=0。
- dmesg: AE gain 0x400→0x530→0x872→…→0x3478（0x640.29~0x640.46），AE 统计看到黑，判定输入为黑而非输出映射错误。

### E4 720p RAW 直采（3A 停止，video11 BA10）
- 59.07/59.54 fps，10 帧 12,902,400B；解码 min=0 max=1023 mean=449.9，相邻像素差 h=288 / v=169 → 噪声图像。
- dmesg: `mipi2-csi2-hw ERR1:0x1000000 (crc,vc: 0)` 连续 2265 条（t=752.75~755.20），随后 `err_data`。
- 结论：sensor 720p 模式 MIPI 数据包 CRC 错误，rkcif 收到的是损坏数据。

### E5 2592 RAW 对照（3A 停止，video11 BA10）
- 29.95fps，CRC 计数 2265→2265（无新增），dmesg 无 csi2 错误。
- 结论：手工 RAW 采集方式本身无问题；CRC 仅出现在 720p 模式，指向 sensor 720p 寄存器配置。

### E6 寄存器静态比对（vendor global + 720 表 vs 上游 mode_1280x720）
- 有效值仅 1 处不同：`0x0084` 上游期望 0x21（模式寄存器写入期间），我们实际为 0x01。
- 上游 mode_1280x720 顺序：0x0084=0x21 → 全部模式寄存器（含 0x0D84~0x0D99 MIPI/模拟）→ 0x0084=0x01。
- 我们的顺序：global 表末尾 0x0084=0x01 → 模式表 33 个寄存器（含 MIPI/模拟）→ 无恢复。
- 结论（根因）：720p 模式寄存器在 `0x0084=0x01`（模拟关闭）状态下写入，MIPI/模拟配置未生效，导致每帧 CRC 错误，ISP 得不到有效帧 → 全黑。

### E7 主页面 AI 答疑 180° 颠倒（2026-12-05 17:41 重启后）

- 现象（用户确认）：预览与成片均上下颠倒，本次重启后出现。
- KO 二进制表比对（vidrec/cmp_ko.py）：
  - 厂商 `orig/gc05a2.ko` 全局表 `0x0101 = 0x03`（H 镜像 + V 翻转 = 180°）
  - 旧/新自定义 `gc05a2_720_renamed.ko` 均为 `0x00`
- 运行时：修复前 i2c 读 `0x0101=0x00`；修复后 `0x0101=0x03`（720p 流期间 `0x0100=0x01`、`0x0101=0x03`）。
- 开机日志：17:41 起自定义驱动持久绑定 `2-0037`；12/3 照片（厂商驱动）文字正向，12/5 17:41 照片（0x00）文字上下颠倒。
- AI 答疑日志：拍照 1280x720、`pictureRotation=0`，随后 `rotatePictureJpg rotation: 180`；s_stream 日志显示答疑取流为 `2592x1944@30`（不是自定义 720p 模式）。
- 结论：自定义驱动方向位与厂商不一致（0x00 vs 0x03），差 180°；软件 180° 补偿后预览/成片翻转。

## 修复

- [gc05a2_720p.c](../src/sensor/gc05a2_720p.c#L233)：全局表 `{0x0101, 0x00}` → `{0x0101, 0x03}`（与厂商一致）；2026-12-05 17:51 设备 chroot 内重编并重启，开机 `bound ok`、IQ bind-mount 正常，`0x0101=0x03`。
- [gc05a2_720p.c](../src/sensor/gc05a2_720p.c#L673-L711)：在 `gc05a2_1280x720_regs` 首部加 `{0x0084,0x21}`、尾部加 `{0x0084,0x01}`，与上游写序一致。
- 2026-12-05 17:22 设备 chroot 内重编 `gc05a2_720_renamed.ko`（27,800B，vermagic 5.10.160 SMP mod_unload aarch64），旧 KO 备份 `gc05a2_720_renamed.ko.bak_20261205_1722`，已重启验证。

## 回归结果（2026-12-05 18:00-18:08）

- 720p ISP：59.96 fps，YAVG=94.4（非黑），dmesg CSI CRC 8→8。
- 720p RAW：60 fps，5 帧，CRC 8→8。
- 恢复 2592：29.9 fps，YAVG=70（非黑），CRC 8→8。
- 720p60 硬编录像（vidrec --copy）：238 帧、59.36 fps、2,590,414 B，CRC 8→8；第 2 秒帧 YAVG=89.7、方向正向（Sprite 标签可读）。首帧为黑（编码起始帧），第 2 秒起正常；该节点 DMABUF EXPBUF 返回 EINVAL，MMAP `--copy` 正常。
- AI 答疑：用户确认方向恢复；s_stream 显示 `2592x1944@30`。
- 相机 App：0x03 下 2592 流为正向（canvas_0 与 panel_conf 截图可证）；17:07 在 0x00 驱动下把 imgrot 调成 180 并持久化，方向修复后该值反了。已将 `/userdisk/cam/ui.conf` 改回 `270 0`，panelshot 确认屏上预览正向；源码默认 `g_img_rot` 同步改为 0。
- 备注：同一 0x03 下，自建 720p 模式输出正向、2592 输出倒向（两者基础读出方向不同），分别与各自软件补偿匹配。

## 结论

- 720p 黑屏双根因（0x0084 写序、IQ 缺 720p LSC）已修复并回归通过。
- 0x0101 方向回归已修复（0x03），AI 答疑方向经用户确认恢复。
