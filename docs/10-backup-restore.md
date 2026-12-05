# 10 · 备份与恢复

> 在动任何分区之前，先有一份**可校验、可回退**的全量备份。
> 本章只讲方法，不附带镜像。

## 1. 分区口径

以设备 `fdisk -l` 的输出为准，典型布局：

| 设备 | 作用 | 大小 |
|---|---|---|
| `mmcblk0p1`–`p8` | uboot / trust / misc / boot / recovery 等 | 小分区 |
| `mmcblk0p9` | `system_a` | 2,560 MB |
| `mmcblk0p10` | `system_b` | 2,560 MB |
| `mmcblk0p11` | `userdata` → `/userdata` | 256 MB |
| `mmcblk0p12` | `userdisk` → `/userdisk` | ≈ 23.7 GB |

实测 `p9 == p10`、`p6 == p7`（A/B 两槽同版本），这是正常的。

## 2. 备份

### 2.1 小分区（p1–p8）

```sh
# 设备上（root）
for i in 1 2 3 4 5 6 7 8 9 10; do
  dd if=/dev/block/mmcblk0p$i of=/userdisk/backup/p$i.img bs=4M
done
sync
```

### 2.2 大分区（p11 / p12）

`p12` 有 23.7 GB，建议**分块传输 + 逐块校验**，失败自动重传：

```sh
# 每 512 MB 一块，设备端算 MD5，本地比对
dd if=/dev/block/mmcblk0p12 bs=512M skip=$N count=1 | md5sum
```

`p11`、`p12` 是**在线快照**（挂载中），两个时刻读出的内容必然不同：

- 传输完整性按块校验；
- 镜像长度必须精确等于分区字节数；
- `ext4` 魔数 `0x53EF` 必须存在；
- 恢复后执行 `e2fsck -fy`，相当于一次"非正常关机"后的日志重放。

### 2.3 配置与小应用

除了分区，另备一份"现网脚本/配置"：

```sh
tar -czf essentials.tar.gz \
  /userdisk/skip_re /userdisk/net /userdisk/ssh /userdisk/diag \
  /userdisk/cam /userdata/cfg 2>/dev/null
```

> BusyBox `tar` 不支持 `-z`，压缩/解压要用 `gzip -dc | tar -x`。

## 3. 校验

至少做三层：

| 层 | 方法 |
|---|---|
| 单文件 | `md5sum` / `sha256sum`，本地与设备端比对 |
| 分块 | 512 MB 一块，逐块 MD5 |
| 结构 | `ext4` 魔数、镜像长度、`e2fsck -fn` |

`e2fsck -fn` 对在线快照通常只报"空闲块/空闲 inode 计数偏差"，属正常；如果有真实目录/位图错误，说明快照跨了写入，需要重做。

## 4. 恢复

### 4.1 能进系统 / 能进 ADB

```sh
# 数据分区（推荐先恢复这两个）
adb push p12.img /userdisk/p12.img
adb shell "dd if=/userdisk/p12.img of=/dev/block/mmcblk0p12 bs=4M; sync"
adb shell "e2fsck -fy /dev/block/mmcblk0p12"

adb push p11.img /userdisk/p11.img
adb shell "umount /userdata; dd if=/userdisk/p11.img of=/dev/block/mmcblk0p11 bs=4M; sync"
adb shell "e2fsck -fy /dev/block/mmcblk0p11"
```

### 4.2 系统分区（p9 / p10）

1. 先看 `cat /proc/cmdline` 的 `root=/dev/block/mmcblk0pN` 与 `androidboot.slot_suffix`；
2. **不要覆盖正在运行的那一槽**；
3. 确认后再 `dd` 到另一槽；
4. 写完 `sync`，重启验证。

### 4.3 完全变砖（Maskrom / Loader）

1. 用 `rkdeveloptool` 或 `RKDevTool` 进入 Maskrom；
2. 偏移与大小**一律以 `fdisk` 输出为准**，不要凭记忆填；
3. 顺序：引导相关小分区 → 系统分区 → `p11`/`p12`；
4. 每步写完做全盘校验；
5. 保留原厂 `boot` / `uboot` 镜像，不要用"通用 RK3562 镜像"。

## 5. 只恢复配置

```sh
adb push essentials.tar.gz /userdisk/
adb shell "cd / && gzip -dc /userdisk/essentials.tar.gz | tar -x"
adb shell "sync"
```

覆盖内容：开机钩子、网络优化、sshd 配置、诊断脚本、相机程序、`/userdata/cfg`。

## 6. 已知限制

- **家长管控是系统预装**（`supportUnInstall=false`），删除会被云端装回；
- 设备存在偶发非计划重启，`/sys/fs/pstore/` 有内核 Oops（`bad PC value`，开机约 75 秒），与本备份流程无关；
- USB ADB 在高负载下会掉枚举，脚本内置"SSH 重置 USB 通道"修复；
- `p11`/`p12` 不含"恢复点之后"的写入。

## 7. 仓库里为什么不放镜像

- 体积：全量备份 ≈ 26 GB；
- 版权：包含厂商系统与私有数据；
- 安全：镜像里有设备唯一标识、账号残留、WiFi 配置。

请自行备份，并把校验值写进你的私有记录，**不要**提交到公开仓库。

---

下一篇：[BUILD](BUILD.md)
