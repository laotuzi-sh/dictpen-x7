# 12 · 内核模块 ABI 对齐方法论（out-of-tree 模块不崩的做法）

> 适用场景：拿到一台封闭设备，内核是厂商自己编的 5.10.160，
> 没有 `/proc/config.gz`、没有 `Module.symvers`、`CONFIG_MODVERSIONS` 关闭，
> 你要往里塞自己编的 `.ko`（存储栈、传感器、编码器……）。
>
> 本文方法在 RK3562 词典笔 X7 上验证：11 个存储模块从"一装就重启"到"挂载读写正常"。
> 相关材料：[`src/abi`](../src/abi)。

---

## 一、为什么直接编会崩

`insmod` 只做两件事：校验 `vermagic`、解析符号。它**不看结构体布局**。

```text
vermagic = "5.10.160 SMP preempt mod_unload aarch64"
```

只要版本号、`SMP`、`preempt`、`mod_unload`、架构这五项对上，模块就会被加载。
而模块代码里所有 `offsetof()` / `sizeof()` 都是**编译期常量**，一旦编译用的头文件配置
和运行内核不同，这些常量就是错的 —— 内核会按自己的布局去写你的结构体，
于是第一次触碰就写坏别人的内存。

典型现象：

- `insmod` 立刻 panic（写坏 `struct device` 的链表指针）；
- 或 `insmod` 成功，但一有 I/O / 一挂载就崩（写坏 `request_queue`）；
- 或 `rmmod` / `umount` 时崩（`inode` / `address_space` 生命周期字段错位）。

---

## 二、四步定位法

### 第 1 步：拿到"运行内核的真实布局"

没有源码就反汇编。内核镜像（`Image.boot_a`）里这几个函数会把偏移写死：

| 想查什么 | 反汇编这些函数 |
|---|---|
| `struct gendisk`、`struct device` | `__device_add_disk` / `device_add` |
| `struct inode`、`i_data`、`i_count` | `inode_init_always` / `inode_init` / `iput` |
| `struct file` | `files_init` |
| `struct super_block` | `sget_fc` |
| `struct request_queue` | `blk_alloc_queue` / `blk_mq_init_allocated_queue` |

```bash
aarch64-none-linux-gnu-objdump -D -b binary -m aarch64 Image.boot_a > dis_fl.txt
grep -n "inode_init_always" dis_fl.txt
```

看到 `add x0, x1, #0x230` 这种立即数，就是 `sizeof(inode)`；
看到 `ldr x0, [x1, #0x150]` 就是某个字段的偏移。
把候选偏移和"开/关某个配置的编译值"对照，就能反推配置。

产物见 [`src/abi/modlayout/dis_fl.txt`](../src/abi/modlayout/dis_fl.txt)（函数流）与
[`dis_load.txt`](../src/abi/modlayout/dis_load.txt)（装载/初始化路径）。

### 第 2 步：写"探针模块"，把编译期常量打印出来

不要去改业务模块，先写一个只打印偏移、不做任何事的最小模块：

```c
// src/abi/lp.c 的核心就这一段
pr_info("LP gendisk fops=%zu queue=%zu priv=%zu flags=%zu state=%zu events=%zu\n",
        offsetof(struct gendisk, fops), offsetof(struct gendisk, queue),
        offsetof(struct gendisk, private_data), offsetof(struct gendisk, flags),
        offsetof(struct gendisk, state), offsetof(struct gendisk, events));
pr_info("LP sizeof(inode)=%zu i_count=%zu i_data=%zu\n",
        sizeof(struct inode), offsetof(struct inode, i_count),
        offsetof(struct inode, i_data));
```

`insmod` 后 `dmesg` 里就是"你的编译值"。与第 1 步的"内核值"逐项相减，
差的字节数直接指向某个配置块：

| 差值 | 通常对应 |
|---|---|
| +0x18 出现在 `struct device` 尾部 | `CONFIG_GENERIC_MSI_IRQ`（`msi_lock` + `msi_list`） |
| +0x20 出现在 `request_queue` | `CONFIG_BLK_CGROUP`（`root_blkg`/`blkg_list`/`bitmap`） |
| +0x10 出现在 `inode` | `CONFIG_CGROUP_WRITEBACK`（`i_wb`/`i_wb_frn_*`） |
| +0x10 且源码里有 `ANDROID_KABI_RESERVE` | 厂商 Android KABI 填充 |

### 第 3 步：改配置，重编

把多出来的配置项关掉（`# CONFIG_XXX is not set`），其它保持，
然后**只用同一份头文件、同一份 `.config`** 重编业务模块。

> 关配置要一次关到位：本例三个配置是叠加的，只关一个仍然崩。

### 第 4 步：验证顺序固定

```text
探针模块 insmod → 打印值全部一致 → 业务模块 insmod → 最小功能（mkfs / mount）
→ 真实 I/O → 卸载
```

一定要把"卸载"当独立验收项。本例就是**前四步全过、卸载崩**，
说明还有一层（`address_space`）没对齐，见 [docs/11](11-usb-storage.md)。

---

## 三、本机型的具体结论

`kernel-develop-5.10` 厂商树 vs 运行内核：

| 配置项 | 厂商树 | 运行内核 |
|---|---|---|
| `CONFIG_GENERIC_MSI_IRQ` | **y** | n |
| `CONFIG_BLK_CGROUP` | **y** | n |
| `CONFIG_CGROUP_WRITEBACK` | **y** | n |
| `CONFIG_MODVERSIONS` | n | n |
| `ANDROID_KABI_RESERVE` | 有（+0x10） | 无 |

因此在这台设备上编译任何 out-of-tree 模块，都必须先按上表改配置，
否则无论是存储栈、`gc05a2_720` 还是编码器模块，都可能"装得上、跑起来崩"。

---

## 四、文件说明（`src/abi/`）

| 文件 | 用途 |
|---|---|
| `lp.c` | `gendisk` / `hd_struct` 偏移探针 |
| `offp/offp.c` | `struct file` / `address_space` 偏移探针 |
| `offp/inodep.c` / `inodep2.c` / `inodep3.c` | `inode` 各版本探针（逐次收敛） |
| `offp/sbp.c` | `super_block` 探针 |
| `offp/build_fix*.sh` / `build_final.sh` | 逐次修正配置后的构建脚本 |
| `offp/load_fix.sh` / `run.sh` / `verify2.sh` | 装载与逐项比对 |
| `modlayout/device.config` | 厂商树的 `.config`（问题根源，勿直接照用） |
| `modlayout/module.h` / `module_patched.h` | 厂商 `module.h` 与修改版对比 |
| `modlayout/dis_fl.txt` / `dis_load.txt` | 内核反汇编取证 |
| `vendor_headers/` | 厂商 `module.h`、`vermagic.h`、`asm/module.h`（GPL 头文件摘录，仅供对照） |

---

## 五、踩过的坑

1. **`vermagic` 一致 ≠ ABI 一致**。别被"能 insmod"骗了。
2. **`panic_on_oops=1`** 意味着一次越界就是整机重启，日志只能靠 `pstore` / `ramoops` 捞，
   所以每次实验前先确认 `pstore` 可读（见 [`src/boot/scan_pstore.py`](../src/boot/scan_pstore.py)）。
3. **`-j1` 编译**。1 GB 内存的机器并行编 `scsi_mod` 会被 OOM killer 干掉，
   症状是"编译莫名其妙失败"，不是代码问题。
4. **不要用 `ANDROID_KABI_RESERVE` 的树去编通用模块**。它给 `inode` 多加 16 字节，
   哪怕其它配置全对也白搭。
5. **`rmmod` 也要测**。很多偏移错位只在释放路径触发（`put_super` / `evict_inode`）。
