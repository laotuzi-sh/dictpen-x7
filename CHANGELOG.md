# 更新记录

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
