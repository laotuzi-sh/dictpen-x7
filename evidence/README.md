# 设备端原始日志（已脱敏）

这些是从设备 `/userdisk/cam/` 拷回的运行日志，用于佐证文档中的结论。已移除序列号、MAC、IP、SSID 等标识。

| 文件 | 内容 | 能证明什么 |
|---|---|---|
| [`camera-stress.log`](camera-stress.log) | 连拍 + 录像压力测试 | 单张 5MP 拍照约 510 ms；RAW 6,469,632 B；DNG 10,078,644 B |
| [`camera-cycle.log`](camera-cycle.log) | 连续拍照循环 | `CmaFree` 232 KB → 8 KB → 0 KB，第 6 次无完成记录（CMA 耗竭） |
| [`camera-rawstress.log`](camera-rawstress.log) | RAW / ISP 模式切换 5 轮 | 720p RAW 60 fps 可出流；`raw S_FMT busy` 需重试 |
| [`camera-perf.log`](camera-perf.log) | 预览/编码分阶段耗时 | 软编 `enc` 25–31 ms/帧，预览降到 20–22 fps |
| [`camera-entry.log`](camera-entry.log) | 退出时守护进程状态 | 一次退出后记录到 14 个 `guardian_run` |

> 这些是**历史版本的现场记录**，不代表当前代码一定复现同样现象。
