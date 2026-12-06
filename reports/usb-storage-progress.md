# 词典笔 X7 —— USB 存储打通进度（2026-12-06）

## 一、今天解决的核心问题：内核模块 ABI 错配

之前所有存储模块（sd_mod / scsi_mod / fat / vfat / exfat）在真机上都会崩溃重启，
根因不是源码逻辑，而是**编译用的头文件配置与运行内核不一致**，导致结构体偏移错位。

用"内核镜像反汇编 + 探测模块打印编译期偏移"双向比对，逐个锁定并修正。

### 1. 三个必须关闭的配置项（内核实际均为关闭）

| 配置项 | 影响的结构体 | 偏移差 |
|---|---|---|
| `CONFIG_GENERIC_MSI_IRQ` | `struct device`（含 msi_lock/msi_list） | +0x18 |
| `CONFIG_BLK_CGROUP` | `struct request_queue`（bitmap/root_blkg/blkg_list） | +0x20 |
| `CONFIG_CGROUP_WRITEBACK` | `struct inode`（i_wb 等） | +0x10 |

判定依据：设备中断控制器是 GICv2、无 ITS/MSI；无 `/sys/kernel/security`；内核 `sizeof(inode)=0x230=560`。

### 2. 验证结果（全部一致）

| 结构体/字段 | 内核真实值（反汇编） | 我们编译值 |
|---|---|---|
| `sizeof(device)` | — | 744 |
| `device.class` | 0x2B8 (696) | 696 |
| `gendisk.fops` | 0x3A0 (928) | 928 |
| `gendisk.queue` | 0x3A8 (936) | 936 |
| `gendisk.private_data` | 0x3B0 (944) | 944 |
| `gendisk.flags` | 0x3B8 (952) | 952 |
| `gendisk.state` | 0x3C0 (960) | 960 |
| `request_queue.limits` | 0x3D8 (984) | 984 |
| `sizeof(inode)` | 0x230 (560) | 560 |
| `inode.i_count` | 320 | 320 |
| `inode.i_data` | 352 | 352 |
| `sizeof(file)` | 0xF8 (248) | 248 |
| `super_block.s_fs_info` | 872 | 872 |
| `super_block.s_instances` | 216 | 216 |
| `super_block.s_id` | 920 | 920 |

反汇编取证函数：`__device_add_disk`、`inode_init_always`、`iput`、`inode_init`、`files_init`、`sget_fc`。

### 3. 顺带解决的挂载缺口

默认挂载 FAT 需要 `nls_iso8859-1`（内核把它编成模块且未随固件提供）。
已把 `CONFIG_NLS_ISO8859_1` / `CONFIG_NLS_UTF8` 由内建改为模块并编译：
`nls_iso8859-1.ko`（245,000 B）、`nls_utf8.ko`（241,824 B）。

### 4. 当前模块清单（/userdisk/usbmods，均为对齐后重编）

```
sg_pool.ko         156,864
scsi_common.ko     313,680
scsi_mod.ko      4,028,776
sd_mod.ko          663,352
nls_cp437.ko       247,672
nls_iso8859-1.ko   245,000
nls_utf8.ko        241,824
fat.ko           2,191,336
vfat.ko            429,280
exfat.ko         2,329,840
usb-storage.ko   2,233,104
uas.ko（旧，未重编）
```

备份：`/userdisk/usbmods_bak_20261206`（改动前的旧版）。
构建脚本：`/userdisk/offp/build_final.sh`，日志 `/userdisk/offp/build_final.log`。

加载清单已更新：`/userdisk/kbuild/usbmods_load.sh`（新增两个 nls 模块，开机由 sysboot.sh 调用）。

### 5. 已通过的功能点

- 11 个模块全部 `insmod` 成功，无 Oops。
- loop 设备 + mkfs.vfat + `mount -t vfat` 成功，写入/读取文件成功（`a.txt`、8 MB 随机文件）。
- 块层（request_queue）、设备层（gendisk/device）在真实 I/O 下工作正常。

## 二、仍存在的两个问题

### 问题 1（阻塞）：FAT 卸载时内核崩溃

现象：`umount` 触发
```
queued_spin_lock_slowpath
truncate_inode_pages_final
fat_evict_inode+0x1c/0xd0 [fat]
iput+0x10c/0x144
fat_put_super+0x28/0x54 [fat]
```
即 `fat_put_super` 里 `iput(sbi->fat_inode)` 拿到的 inode 指针无效（映射地址落在内核镜像区）。
`sizeof(inode)`、`i_data`、`s_fs_info` 均已核对一致，说明还有 `struct address_space` 或
`struct msdos_sb_info` 相关的细节未对齐，或存在 inode 生命周期问题。

待查方向：
1. 打印我们编译期 `sizeof(address_space)` 与内核值对比（当前 160）。
2. 用 `exfat` 做同样测试，判断是否 FAT 专有。
3. 只读挂载（`-o ro`）后卸载，判断是否与回写路径有关。

### 问题 2（会导致随机重启）：相机 720p 驱动换绑导致开机 panic

`pstore` 多次记录（08:56、09:12）：
```
pc : sditf_get_hdr_mode+0x40/0xc8
lr : sditf_get_set_fmt+0x34/0x3a8
rkisp_update_sensor_info <- rkisp_runtime_resume
Comm: rkaiq_3A_server
```
即开机约 8 秒、`rkaiq_3A_server` 起来后，`rkisp` 在取 sensor 信息时空指针崩溃，
`panic_on_oops=1` → 整机重启。

可疑来源：`/userdisk/skip_re/skip_login.sh` 阶段 3（`load_gc05a2.sh`）换绑
`gc05a2_720`。该模块编译于 `/userdisk/gc05a2build/kernel-develop-5.10`，其 `.config` 里
`GENERIC_MSI_IRQ=y`，且该树 `struct inode` 还带 `ANDROID_KABI_RESERVE`（再多 16 字节），
与运行内核存在多重布局差异。

建议（未执行）：
1. 临时停用阶段 3（保留原厂 `gc05a2`），让设备先稳定；
2. 需要 720p 时，用与本次相同的方法（关闭三项配置）重编 `gc05a2_720` 与
   `rk_vcodec_dictpen`，再手动换绑验证，验证通过后才写回开机脚本；
3. 增加"连续启动失败 N 次即跳过阶段 3"的保险。

## 三、下一步最小验证路径

1. 插 U 盘（经 Type-C OTG 转接头，`dr_mode=otg` 需要角色检测才会出现 Host 根集线器）。
2. `dmesg | tail` 确认 `usb-storage` 识别、`/dev/sdX` 出现、`/proc/partitions` 有分区。
3. 挂载读文件 → 写文件 → 卸载，重点观察卸载是否仍崩溃。
4. 若卸载崩溃稳定复现，按"问题 1"三个方向继续定位。

## 四、复现命令速查

```sh
# 设备入口
ssh -p 2222 -i ssh/id_ed25519 root@<DEVICE_IP>

# 重新加载存储栈
cd /userdisk/usbmods
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 nls_iso8859-1 nls_utf8 fat vfat exfat usb-storage; do
  insmod ./$m.ko
done

# 全量重编（约 70 秒，-j1 防内存不足）
sh /userdisk/offp/build_final.sh
```
