# 文档摘录：Rockchip_Developer_Guide_MPP_CN.md（本地 mpp-1.0.6 源码包）

源文件：`<PROJECT_ROOT>\mpp\mpp-1.0.6\doc\Rockchip_Developer_Guide_MPP_CN.md`
摘录方式：原文逐行引用，行号为该文件内行号（未改写任何文字）。

---

## 摘录 1：支持的硬件平台列表（第 73–82 行）

```
### 1.3.2 硬件平台支持

支持瑞芯微主流的各种系列芯片平台：

RK3288系列，RK3368系列，RK3399系列，RK3588系列

RK30xx系列，RK312x系列芯片，RK322x系列芯片，RK332x系列

RV1109 / RV1126系列（注：RV1107/RV1108会逐步退出支持）
```

**要点：该“支持的硬件平台”列表中没有出现 RK3562。**

---

## 摘录 2：编码器硬件类型（第 733–736 行）

```
从MPP_ENC_CMD_BASE到MPP_ENC_CMD_END之间的命令为编码器的control接口命令，其中配置命令的MPP_ENC_SET/GET_ CFG已经做为基本的配置命令在3.5.1进行了介绍。剩下的命令在下面进行简要的介绍，其中的命令与编码器硬件相关，只有部分硬件支持。

目前MPP支持的编码器硬件分为vepu系列和rkvenc系列，vepu系列支持H.264编码，vp8编码和jpeg编码，配备于绝大多数RK芯片中。rkvenc系列只支持H.264编码，目前只配备于RV1109/RV1126系统芯片，其支持的编码功能相对于vepu系统会更多更强。
```

**要点：文档把编码硬件分为 vepu 系列与 rkvenc 系列，文中称 rkvenc 只配备于 RV1109/RV1126；文档全文没有对 RK3562 的编码器位置/节点名作任何说明。**

---

## 文档未覆盖的内容（不要据此推断为事实）

- 该文档**没有**出现 “RK3562” 字样（已用 Grep 在整份 CN 文档中检索 `3562`，无匹配）。
- 该文档**没有**说明 RK3562 的 VENC 设备节点名（是否 `/dev/rkvenc`）、是否需要在 DTS 中启用。
- 结论只能来自设备实测：见 `02_dev_nodes/` 与 `03_dmesg/`。

---

## 补充：MPP 源码对 RK3562 的定义（mpp_soc.cpp 第 946–957 行）

源文件：`<PROJECT_ROOT>\mpp\mpp-1.0.6\osal\mpp_soc.cpp`

```
    {   /*
         * rk3562 has codec:
         * 1 - RK H.264/H.265/VP9 4K decoder
         * 2 - RK H.264 1080P encoder
         * 3 - RK jpeg decoder
         */
        "rk3562",
        ROCKCHIP_SOC_RK3562,
        HAVE_RKVDEC | HAVE_RKVENC | HAVE_JPEG_DEC,
        {   &vdpu382_lite, &rkjpegd, NULL, NULL, NULL, NULL, },
        {   &vepu540c_no_hevc, NULL, NULL, NULL, },
    },
```

**要点：MPP 库的 SoC 定义认为 RK3562 具备 H.264 1080P 编码能力（`HAVE_RKVENC`），
但这是“库的编译期能力声明”，不代表本机固件/内核已注册并暴露该设备。
本机事实以 `/proc/mpp_service/supports-device` 只列出 RKVDEC / RKJPEGD 为准。**
