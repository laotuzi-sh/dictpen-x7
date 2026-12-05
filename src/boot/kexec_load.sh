#!/bin/sh
# 仅加载（不执行）kexec，用于验证镜像与内存布局
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
CMDLINE="earlycon=uart8250,mmio32,0xff210000 console=ttyFIQ0 ro rootwait loglevel=0 driver_async_probe=sdhci-dwcmshc,dwmmc_rockchip,rockchip-drm androidboot.slot_suffix=_a root=/dev/mmcblk0p9"
echo "== load =="
kexec -l /userdisk/boot/Image --dtb=/userdisk/boot/dtb_venc.dtb --command-line="$CMDLINE"
echo "load_rc=$?"
ls -l /sys/kernel/kexec_loaded 2>&1
echo "== dmesg =="
dmesg | tail -n 6
