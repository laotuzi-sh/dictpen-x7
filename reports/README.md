# 报告与证据索引

| 文件 | 内容 | 证据等级 |
|---|---|---|
| [`vendor-analysis-20261128.md`](vendor-analysis-20261128.md) | 设备基线、相机链路、V4L2 能力、MPP 能力、缺陷清单、CPU 调频与 IQ 特调、WiFi 优化 | `[实测]` + `[既往实测]` |
| [`hd-video-evidence.md`](hd-video-evidence.md) | "高清录像不可行"证据包：设备节点、MPP 能力表、dmesg、软编样本 | `[实测]` |
| [`debug-isp-720p-black.md`](debug-isp-720p-black.md) | 720p 全黑的排查过程与根因（`0x0084` 写序） | `[实测]` |
| [`handover-ota.md`](handover-ota.md) | OTA 注入项目的交接说明：RKAF 布局、CRC、两轮实验、复现步骤、下一步 | `[实测]` |
| [`iq/gc05a2_720lsc.json`](iq/gc05a2_720lsc.json) | 720p IQ 补丁（`resolutionAll` + 15 张 LSC 表） | 标定数据 |

## 说明

- 报告中的设备 IP、序列号、MAC、SSID、口令与哈希**已全部替换为占位符**；
- 报告里的路径可能仍引用作者本机目录（`<PROJECT_ROOT>` / `<HOME>`），阅读时按你的环境替换；
- `[推测]` 标记的结论不能当作事实，继续工作前请自行复核。
