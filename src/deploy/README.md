# 实验期部署 / 诊断脚本

这里是从实际调试过程中保留下来的脚本，共 120 余个，覆盖：

- 内核模块加载与布局对比（`loadmods.sh`、`cmpmod.sh`、`modoff.sh`）
- DTB / FIT / misc 解析与重打包（`dumpbootb.sh`、`fit_detail.py`、`gen_misc.py`）
- 分区、SD、USB 角色与恢复（`part_to_disk.sh`、`usbrole.sh`、`usbrecover.sh`）
- pstore / oops / kprobe / 反汇编排查（`pstore_dump.sh`、`kprobe.sh`、`objdump_run.sh`）
- 相机与显示状态检查（`camprobe.sh`、`diag_state.sh`）

## 使用前必读

⚠️ **这些不是产品代码，是一次性调试脚本。**

1. 很多脚本硬编码了 `/userdisk/...`、`/userdisk/gc05a2build/...` 等路径，**你的部署不一定相同**；
2. 部分脚本会写 `misc`、`boot`、USB 角色或内核模块，**具有破坏性**；
3. 没有统一的错误处理、没有回滚、没有跨版本验证；
4. 文件名相近的脚本可能是不同实验的产物，**先读再跑**。

建议只把它们当作"当时怎么排查的"参考，不要直接批量执行。

## 相对可复用的几个

| 脚本 | 用途 |
|---|---|
| `bootslot.sh` | 查看当前槽位与 `misc` 状态 |
| `diag_state.sh` | 汇总相机/DRM/进程/日志状态 |
| `pstore_dump.sh` | 导出 pstore 崩溃现场 |
| `cmpmod.sh` / `cmpsize.sh` | 对比模块与文件大小 |
| `check_layout.sh` | 校验当前分区布局 |
| `usbdiag.sh` | USB 枚举与角色诊断 |

其余脚本请按需阅读。
