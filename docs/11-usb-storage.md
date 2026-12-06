# 11 · USB 主机存储打通（OTG U 盘）

> 状态：🟡 **挂载读写成功、卸载必崩**。
> 时间：2026-12-05 ~ 2026-12-06。
> 相关代码：[`src/abi`](../src/abi)（内核模块 ABI 对齐）、[`src/deploy`](../src/deploy)（设备端装载脚本）、
> 原始进度记录：[reports/usb-storage-progress.md](../reports/usb-storage-progress.md)。

---

## 一、问题是什么

X7 的 USB 口默认只做 MTP（device 模式）。目标是把 Type-C OTG 转接头插上 U 盘后，
系统能识别块设备、挂载 vfat/exfat、正常读写。

原厂固件把存储栈**全部裁掉了**：

| 能力 | 原厂状态 |
|---|---|
| `usb-storage` / `uas` | 未编译 |
| `scsi_mod` / `sd_mod` | 未编译 |
| `fat` / `vfat` / `exfat` | 未编译 |
| `nls_cp437` / `nls_iso8859-1` / `nls_utf8` | 未编译（其中 iso8859-1、utf8 是内置） |

所以第一版做法很直接：从同版本内核树里把这些模块编成 `.ko`，拷到 `/userdisk/usbmods`，`insmod`。

**结果：每一个模块 `insmod` 都会 panic 重启。**

不是源码 bug，而是**编译时的内核配置与运行内核不一致**，导致结构体偏移错位，
模块一碰真实结构体就越界。

---

## 二、根因：三个配置项造成结构体偏移差

用"内核镜像反汇编 + 探测模块打印编译期偏移"双向比对，逐项定位到三处：

| 配置项 | 影响的结构体 | 偏移差 | 本机真实值 |
|---|---|---|---|
| `CONFIG_GENERIC_MSI_IRQ` | `struct device`（`msi_lock` / `msi_list`） | +0x18 | **关闭** |
| `CONFIG_BLK_CGROUP` | `struct request_queue`（`bitmap` / `root_blkg` / `blkg_list`） | +0x20 | **关闭** |
| `CONFIG_CGROUP_WRITEBACK` | `struct inode`（`i_wb` 等） | +0x10 | **关闭** |

判定依据（三条互相独立）：

1. 中断控制器是 **GICv2**，无 ITS/MSI → `GENERIC_MSI_IRQ` 不可能为 `y`；
2. `/sys/kernel/security` 不存在、`request_queue` 尾部无 cgroup 指针 → `BLK_CGROUP` 关闭；
3. 内核反汇编里 `sizeof(inode)=0x230=560`，比开了 `CGROUP_WRITEBACK` 的布局小 0x10。

而我们用来编译的树（`kernel-develop-5.10`）里这三项都是 `y` —— 见
[`src/abi/modlayout/device.config`](../src/abi/modlayout/device.config)。

> 这就是"为什么 `vermagic` 对得上、模块却一装就崩"的完整解释：
> 本内核 **`# CONFIG_MODVERSIONS is not set`**，`vermagic` 只校验版本号与 SMP/预抢占标志，
> **不校验结构体布局**。配置不同 = 布局不同 = 静默内存越界。

---

## 三、验证：编译值与内核真实值逐个对齐

反汇编取证函数：`__device_add_disk`、`inode_init_always`、`iput`、`inode_init`、
`files_init`、`sget_fc`（脚本：[`src/abi/modlayout/dis_load.txt`](../src/abi/modlayout/dis_load.txt)、
[`dis_fl.txt`](../src/abi/modlayout/dis_fl.txt)）。

| 结构体 / 字段 | 内核真实值（反汇编） | 我们编译值 | 结果 |
|---|---|---|---|
| `sizeof(device)` | — | 744 | 挂载 I/O 下无异常 |
| `device.class` | 0x2B8 (696) | 696 | ✅ |
| `gendisk.fops` | 0x3A0 (928) | 928 | ✅ |
| `gendisk.queue` | 0x3A8 (936) | 936 | ✅ |
| `gendisk.private_data` | 0x3B0 (944) | 944 | ✅ |
| `gendisk.flags` | 0x3B8 (952) | 952 | ✅ |
| `gendisk.state` | 0x3C0 (960) | 960 | ✅ |
| `request_queue.limits` | 0x3D8 (984) | 984 | ✅ |
| `sizeof(inode)` | 0x230 (560) | 560 | ✅ |
| `inode.i_count` | 320 | 320 | ✅ |
| `inode.i_data` | 352 | 352 | ✅ |
| `sizeof(file)` | 0xF8 (248) | 248 | ✅ |
| `super_block.s_fs_info` | 872 | 872 | ✅ |
| `super_block.s_instances` | 216 | 216 | ✅ |
| `super_block.s_id` | 920 | 920 | ✅ |

探测模块源码：[`src/abi/lp.c`](../src/abi/lp.c)（打印 `gendisk` / `hd_struct` 偏移）、
[`src/abi/offp/offp.c`](../src/abi/offp/offp.c)、`inodep*.c`、`sbp.c`。

---

## 四、顺带补掉的挂载缺口：NLS

挂 vfat 时 `mount` 会去加载 `nls_iso8859-1`，而原厂把它**编成模块且没有随固件提供**，
于是 `mount` 直接 `-EINVAL`。处理方式：把这几个 NLS 由内建改为模块后编出来。

| 模块 | 体积 |
|---|---|
| `nls_iso8859-1.ko` | 245,000 B |
| `nls_utf8.ko` | 241,824 B |

---

## 五、最终模块清单

全部重编、全部 `insmod` 无 Oops：

```text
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
```

- 备份（改动前旧版）：`/userdisk/usbmods_bak_20261206`
- 构建脚本：`/userdisk/offp/build_final.sh`（[`src/abi/offp/build_final.sh`](../src/abi/offp/build_final.sh)）
- 装载清单：`/userdisk/kbuild/usbmods_load.sh`（新增两个 nls，开机由 `sysboot.sh` 调用）

**已通过的功能点**

- 11 个模块全部 `insmod` 成功，无 Oops；
- `loop` 设备 + `mkfs.vfat` + `mount -t vfat` 成功，写入/读取 8 MB 随机文件正确；
- 真实 I/O 下块层（`request_queue`）与设备层（`gendisk`/`device`）工作正常。

---

## 六、未解决的问题

### 问题 1（阻塞）：`umount` 时内核崩溃

```text
queued_spin_lock_slowpath
truncate_inode_pages_final
fat_evict_inode+0x1c/0xd0 [fat]
iput+0x10c/0x144
fat_put_super+0x28/0x54 [fat]
```

即 `fat_put_super` 里 `iput(sbi->fat_inode)` 拿到无效 inode 指针（映射地址落在内核镜像区）。
`sizeof(inode)`、`i_data`、`s_fs_info` 都已核对一致，说明仍有 `struct address_space`
或 `struct msdos_sb_info` 细节未对齐，或者存在 inode 生命周期问题。

待查方向：

1. 打印编译期 `sizeof(address_space)` 与内核值对比（当前 160）；
2. 用 `exfat` 做同样测试，判断是否 FAT 专有；
3. `mount -o ro` 后卸载，判断是否与回写路径有关。

> 实用规避：**在 X7 上访问 U 盘期间不要主动 `umount`**，用完直接拔或重启。
> 只读挂载 + 拷完就断电是当前唯一稳定的用法。

### 问题 2（会随机重启）：`gc05a2_720` 换绑导致开机 panic

`pstore` 多次记录（08:56、09:12）：

```text
pc : sditf_get_hdr_mode+0x40/0xc8
lr : sditf_get_set_fmt+0x34/0x3a8
rkisp_update_sensor_info <- rkisp_runtime_resume
Comm: rkaiq_3A_server
```

开机约 8 秒、`rkaiq_3A_server` 起来后，`rkisp` 在取 sensor 信息时空指针崩溃，
`panic_on_oops=1` → 整机重启。

可疑来源：`/userdisk/skip_re/skip_login.sh` 阶段 3（`load_gc05a2.sh`）换绑
`gc05a2_720`。该模块编译于 `/userdisk/gc05a2build/kernel-develop-5.10`，
其 `.config` 里 `GENERIC_MSI_IRQ=y`，且该树 `struct inode` 还带 `ANDROID_KABI_RESERVE`
（再多 16 字节），与运行内核存在多重布局差异 —— **和 USB 存储是同一个病根**。

建议（尚未执行）：

1. 临时停用阶段 3（保留原厂 `gc05a2`），先让设备稳定；
2. 需要 720p 时，用 [docs/12](12-kernel-module-abi.md) 的方法重编 `gc05a2_720` 与
   `rk_vcodec_dictpen`，手动换绑验证通过后再写回开机脚本；
3. 增加"连续启动失败 N 次即跳过阶段 3"的保险。

---

## 七、复现命令速查

```sh
# 设备入口（地址按你自己的网络改）
ssh -p 2222 -i ssh/id_ed25519 root@<LAN_IP>

# 重新加载存储栈
cd /userdisk/usbmods
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 nls_iso8859-1 nls_utf8 \
         fat vfat exfat usb-storage; do
  insmod ./$m.ko
done

# 全量重编（约 70 秒，-j1 防内存不足）
sh /userdisk/offp/build_final.sh

# 观察识别情况
dmesg | tail -30
cat /proc/partitions
```

> `dr_mode=otg` 需要角色检测才会出现 Host 根集线器，必须用**带 OTG 角色识别的
> Type-C 转接头**，纯充电转接头不行。

---

## 八、结论

1. RK3562 + 5.10.160 上，**模块能不能装，取决于头文件配置，而不是 vermagic**。
   `MODVERSIONS` 关闭时，配置不一致 = 静默越界，症状是"一 insmod 就重启"，很难反推。
2. 三处配置（`GENERIC_MSI_IRQ` / `BLK_CGROUP` / `CGROUP_WRITEBACK`）是这台设备上
   **所有 out-of-tree 模块**的共同坑，不止存储栈。
3. 打通到"挂载 + 读写"只差配置对齐；`umount` 崩溃属于更深层的 `address_space` /
   inode 生命周期问题，尚未定位，**如实记录为未完成**。
