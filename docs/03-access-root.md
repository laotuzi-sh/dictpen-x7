# 03 · 访问、root 与开机钩子

> 这一章解释"为什么一开始什么都做不了"，以及后来怎么把 ADB / SSH 变成稳定通道。
> 涉及的口令与哈希已全部移除，只保留机制。

## 1. 第一道门：ADB 全局鉴权

设备打开了 ADB，但 `adb shell` 会提示：

```text
login with "adb shell auth" to continue.
```

机制：

- `/usr/bin/adb_auth.sh` 把输入口令做哈希，与脚本末尾的哈希比对；
- 比对通过后写 `/tmp/.adb_auth_verified`（权限 666）；
- `adbd` 看到该标记才放行。

实测的三个关键点：

| 观察 | 结论 |
|---|---|
| `adb devices` 能看到设备，但 `adb shell` 要求 auth | ADB 通道本身是通的 |
| `adb forward` 的 14 个端口全部返回同一句提示 | **鉴权是全局的**，不是只拦 shell |
| `adb pull` / `push` / `reboot` 同样失败 | 所有 adbd 服务都被拦 |
| 重启后标记消失 | `/tmp` 是 tmpfs，必须靠开机钩子重建 |

> 不同固件版本可能用 SHA256，也可能换脚本路径。**以设备上实际的 `adb_auth.sh` 为准**。

## 2. 拿到 root 之后的持久化

一旦拿到一次 root（社区工具链或已知口令），要做的不是"每次手动 auth"，而是**让每次开机自动恢复免密标记**：

```sh
# /userdisk/skip_re/skip_login.sh 末尾（S99 阶段执行）
touch /tmp/.adb_auth_verified
chmod 666 /tmp/.adb_auth_verified
touch /userdata/.adb_auth_verified
chmod 666 /userdata/.adb_auth_verified
```

`src/hooks/skip_login_final.sh` 还做了这些事：

1. **SSH 优先占住 2222**：先起 `sshd`，避免被 adbd 抢占；
2. **ConfigFS 修复**：正确指向 `../../functions/ffs.adb`，处理悬空链接；
3. **网络优化守护**：清掉历史遗留的 6 Mbps 限速、关 `power_save`、修 `scan_freq`；
4. **监控拉起**：`/userdisk/diag/monwatch.sh`（注意先 `mkdir -p`，否则首次部署不启动）；
5. **相机钩子**：调用 `cam/boot.sh` 拉起 `camserve` / `camwatch`。

## 3. SSH 通道

- `sshd` 跑在 2222（备用 2223），**仅公钥登录**；
- 主机密钥与 `authorized_keys` 放 `/userdisk/ssh/`；
- 原厂 `/etc/shadow` 的 root 口令未知，社区工具有两种做法：
  - 用 bind mount 覆盖 `/etc/shadow`（重启自动还原）；
  - 或直接把公钥写进 `authorized_keys`，完全免密。
- 仓库**不包含**任何私钥；请自己 `ssh-keygen` 并只把公钥推到设备。

```bash
ssh-keygen -t ed25519 -f ~/.ssh/dictpen
# 把 ~/.ssh/dictpen.pub 内容追加到设备 /userdisk/ssh/authorized_keys
ssh -i ~/.ssh/dictpen -p 2222 root@<DEVICE_IP>
```

## 4. 开机钩子的落点

实测可用的一条链：

```text
S01systeminit（原厂）
  └─ 加载 gc05a2.ko、拉起 rkaiq_3A_server / CaptureFrame
S99（原厂脚本的末尾，被追加）
  └─ /userdisk/skip_re/skip_login.sh
       ├─ 重建 ADB 免密标记
       ├─ 起 sshd（2222）
       ├─ 应用网络优化 + 守护
       ├─ /userdisk/cam/boot.sh（camserve 8080 / camwatch 手势）
       └─ 按需换绑 gc05a2_720 / 加载 rk_vcodec.ko
```

> 这个钩子是**唯一入口**，改坏会同时影响 SSH、ADB、网络与相机。
> `cam/verify.sh` 会用 `sed -i` 直接改它——**这不是好习惯**，见 [09 缺陷审计](09-bug-audit.md)。

## 5. 网络优化（实测数据）

| 指标 | 优化前 | 优化后 |
|---|---|---|
| 下载吞吐 | 0.98–1.64 MB/s | 5.63–5.95 MB/s |
| 网关 ping 平均 | 10.6 ms | 2.85 ms |
| ping 最大 | 122 ms | 7.0 ms |
| 丢包 | 偶发 5% | 0% |

根因：上周弱网脚本留下的 `iw set bitrates legacy-5 6`（6 Mbps 限速）没有恢复；另外 `scan_freq` 写成 `2457` 而 AP 实际在 `2422`，导致 2.4G 扫不到。

修复脚本：`src/camera/wifi_restore.sh`、`src/hooks/netopt.sh`。

注意：本机 `wpa_supplicant` **不支持**全局 `power_save=0` 字段，写进去会导致配置解析失败、WiFi 起不来；必须用 `iw dev wlan0 set power_save off`。

## 6. 风险

| 操作 | 风险 | 回退 |
|---|---|---|
| `adb shell auth` 口令 | 每版固件可能不同；错误会锁 | 无，需重新获取 |
| 改 `skip_login.sh` | 破坏开机链，可能无 SSH/ADB | 备份原文件，Maskrom |
| 端口 53 回退 | 把 ADB 暴露到局域网 | 关闭回退分支 |
| `sshd` 2222 | 与 adbd 抢端口 | 改 2223 |
| `/etc/shadow` bind mount | 重启还原，但运行期 root 口令被替换 | `umount` |

## 7. 最小安全实践

1. **只公钥登录**，禁用密码；
2. 不把 5555 暴露到局域网（本项目已主动关闭）；
3. `skip_login.sh` 改动前先 `cp` 备份；
4. 任何"改钩子"的脚本先做语法检查（`sh -n`），再落盘；
5. 保留一条**不依赖钩子**的恢复路径（Maskrom / Loader）。

---

下一篇：[04 · 自研相机](04-camera.md)
