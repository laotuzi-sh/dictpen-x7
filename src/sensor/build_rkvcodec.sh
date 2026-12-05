#!/bin/sh
# 构建带 RKVENC 的 rk_vcodec.ko（持出到 /userdisk/gc05a2build/rk_vcodec_venc.ko）
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
K=/userdisk/gc05a2build/kernel-develop-5.10
cd "$K"
MK="make ARCH=arm64 CROSS_COMPILE= CC=gcc HOSTCC=gcc LD=ld AR=ar NM=nm OBJCOPY=objcopy OBJDUMP=objdump STRIP=strip"

echo "=== 1. 版本对齐 5.10.160 ==="
sed -i 's/^VERSION = .*/VERSION = 5/' Makefile
sed -i 's/^PATCHLEVEL = .*/PATCHLEVEL = 10/' Makefile
sed -i 's/^SUBLEVEL = .*/SUBLEVEL = 160/' Makefile
sed -i 's/^EXTRAVERSION = .*/EXTRAVERSION =/' Makefile
head -5 Makefile

echo "=== 2. defconfig ==="
$MK rockchip_defconfig

echo "=== 3. config ==="
scripts/config --set-str LOCALVERSION ""
scripts/config --disable LOCALVERSION_AUTO
scripts/config --disable MODVERSIONS
scripts/config --disable MODULE_SIG
scripts/config --disable MODULE_SIG_ALL
scripts/config --disable DEBUG_INFO_BTF
scripts/config --enable SMP
scripts/config --enable MODULE_UNLOAD
scripts/config --disable PREEMPT
scripts/config --disable PREEMPT_VOLUNTARY
scripts/config --disable SECURITY_SELINUX
scripts/config --disable SECURITY_APPARMOR
scripts/config --disable SYSTEM_TRUSTED_KEYRING
scripts/config --set-str SYSTEM_TRUSTED_KEYS ""
scripts/config --disable DEBUG_INFO
scripts/config --disable MODULE_COMPRESS
scripts/config --disable TRACING
scripts/config --disable FTRACE
# 与厂商 5.10.160 内核对齐：关闭其未启用的调试/加固/可选驱动符号
scripts/config --disable BUG_ON_DATA_CORRUPTION
scripts/config --disable DEBUG_LIST
scripts/config --disable FORTIFY_SOURCE
scripts/config --disable HARDENED_USERCOPY
scripts/config --disable ROCKCHIP_IPA
scripts/config --disable ROCKCHIP_OPP
scripts/config --module ROCKCHIP_MPP_SERVICE
# 与设备已部署模块对齐的最小集合：rkvdec2 + vdpu2 + jpgdec，另加 rkvenc2
scripts/config --disable ROCKCHIP_MPP_RKVDEC
scripts/config --enable ROCKCHIP_MPP_RKVDEC2
scripts/config --disable ROCKCHIP_MPP_RKVENC
scripts/config --enable ROCKCHIP_MPP_RKVENC2
scripts/config --disable ROCKCHIP_MPP_VDPU1
scripts/config --disable ROCKCHIP_MPP_VEPU1
scripts/config --enable ROCKCHIP_MPP_VDPU2
scripts/config --disable ROCKCHIP_MPP_VEPU2
scripts/config --disable ROCKCHIP_MPP_IEP2
scripts/config --enable ROCKCHIP_MPP_JPGDEC
scripts/config --disable ROCKCHIP_MPP_AV1DEC
scripts/config --disable ROCKCHIP_MPP_VDPP
$MK olddefconfig
grep -E "CONFIG_(ROCKCHIP_MPP|MODVERSIONS|MODULE_SIG|SMP|MODULE_UNLOAD)" .config || true

echo "=== 4. modules_prepare ==="
$MK modules_prepare -j1

echo "=== 5. 编译 rk_vcodec.ko ==="
$MK M=drivers/video/rockchip/mpp clean
$MK M=drivers/video/rockchip/mpp rk_vcodec.ko -j1 KBUILD_MODPOST_WARN=1

echo "=== 6. 输出 ==="
ls -l drivers/video/rockchip/mpp/rk_vcodec.ko
strings drivers/video/rockchip/mpp/rk_vcodec.ko | grep -m1 vermagic
strings drivers/video/rockchip/mpp/rk_vcodec.ko | grep -oE "mpp_rkvenc2?\.c" | sort -u
cp -f drivers/video/rockchip/mpp/rk_vcodec.ko /userdisk/gc05a2build/rk_vcodec_venc_min.ko
ls -l /userdisk/gc05a2build/rk_vcodec_venc_min.ko
nm -u drivers/video/rockchip/mpp/rk_vcodec.ko | awk '{print $2}' | sort -u > /userdisk/gc05a2build/rk_vcodec_undef.txt
echo "undefined symbols: $(wc -l < /userdisk/gc05a2build/rk_vcodec_undef.txt)"
echo BUILD_VCODEC_DONE
