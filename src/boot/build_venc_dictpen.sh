#!/bin/sh
# 用词典笔原厂 defconfig 重建含 rkvenc2 的 rk_vcodec.ko
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
K=/userdisk/gc05a2build/kernel-develop-5.10
cd "$K"
MK="make ARCH=arm64 CROSS_COMPILE= CC=gcc HOSTCC=gcc LD=ld AR=ar NM=nm OBJCOPY=objcopy OBJDUMP=objdump STRIP=strip"

sed -i 's/^VERSION = .*/VERSION = 5/' Makefile
sed -i 's/^PATCHLEVEL = .*/PATCHLEVEL = 10/' Makefile
sed -i 's/^SUBLEVEL = .*/SUBLEVEL = 160/' Makefile
sed -i 's/^EXTRAVERSION = .*/EXTRAVERSION =/' Makefile

$MK rk3562_linux_dictpen_defconfig
scripts/config --set-str LOCALVERSION ""
scripts/config --disable LOCALVERSION_AUTO
scripts/config --disable MODVERSIONS
scripts/config --disable MODULE_SIG
scripts/config --disable MODULE_SIG_ALL
scripts/config --disable DEBUG_INFO_BTF
scripts/config --enable SMP
scripts/config --enable MODULE_UNLOAD
scripts/config --disable ROCKCHIP_OPP
scripts/config --disable ROCKCHIP_IPA
scripts/config --module ROCKCHIP_MPP_SERVICE
scripts/config --enable ROCKCHIP_MPP_RKVDEC2
scripts/config --enable ROCKCHIP_MPP_VDPU2
scripts/config --enable ROCKCHIP_MPP_JPGDEC
scripts/config --enable ROCKCHIP_MPP_RKVENC2
$MK olddefconfig

$MK modules_prepare -j1 >/tmp/mp.log 2>&1 || { tail -30 /tmp/mp.log; exit 1; }
$MK M=drivers/video/rockchip/mpp clean
$MK M=drivers/video/rockchip/mpp rk_vcodec.ko -j1 >/tmp/mpp_build.log 2>&1 || { tail -40 /tmp/mpp_build.log; exit 1; }
cp drivers/video/rockchip/mpp/rk_vcodec.ko /userdisk/gc05a2build/rk_vcodec_dictpen.ko
ls -l /userdisk/gc05a2build/rk_vcodec_dictpen.ko
echo BUILD_OK
