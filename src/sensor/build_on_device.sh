#!/bin/sh
# 在词典笔 Alpine chroot 内构建 gc05a2 720p60 模块
# 注意：Rockchip 的 scripts/gcc-wrapper.py 不兼容新版 binutils，全流程用 CC=gcc 绕过
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
K=/userdisk/gc05a2build/kernel-develop-5.10
cd "$K"
MK="make ARCH=arm64 CROSS_COMPILE= CC=gcc HOSTCC=gcc LD=ld AR=ar NM=nm OBJCOPY=objcopy OBJDUMP=objdump STRIP=strip"

echo "=== 0. tree version ==="
head -6 Makefile
free -m | head -2

echo "=== 1. 对齐内核版本 5.10.160（vermagic 必须匹配） ==="
sed -i 's/^VERSION = .*/VERSION = 5/' Makefile
sed -i 's/^PATCHLEVEL = .*/PATCHLEVEL = 10/' Makefile
sed -i 's/^SUBLEVEL = .*/SUBLEVEL = 160/' Makefile
sed -i 's/^EXTRAVERSION = .*/EXTRAVERSION =/' Makefile
head -6 Makefile

echo "=== 2. defconfig ==="
if [ -f arch/arm64/configs/rockchip_defconfig ]; then
    $MK rockchip_defconfig
elif [ -f arch/arm64/configs/rk3562_defconfig ]; then
    $MK rk3562_defconfig
else
    $MK defconfig
fi

echo "=== 3. 关键配置 ==="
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
scripts/config --enable MEDIA_SUPPORT
scripts/config --enable VIDEO_V4L2
scripts/config --enable MEDIA_CONTROLLER
scripts/config --module VIDEO_GC05A2
# 仅编模块：关闭会引入额外主机工具/生成依赖的选项
scripts/config --disable SECURITY_SELINUX
scripts/config --disable SECURITY_APPARMOR
scripts/config --disable SYSTEM_TRUSTED_KEYRING
scripts/config --set-str SYSTEM_TRUSTED_KEYS ""
scripts/config --disable DEBUG_INFO
scripts/config --disable MODULE_COMPRESS
# 厂商内核未导出 kmem_cache_alloc_trace，必须关闭 TRACING 让 kmalloc 走普通路径
scripts/config --disable TRACING
scripts/config --disable FTRACE
$MK olddefconfig

grep -E "^CONFIG_(SMP|MODULE_UNLOAD|MODVERSIONS|PREEMPT|LOCALVERSION|VIDEO_GC05A2|MEDIA_CONTROLLER)=" .config || true

echo "=== 4. modules_prepare ==="
$MK modules_prepare -j1

echo "=== 5. 编译 gc05a2.ko ==="
$MK M=drivers/media/i2c gc05a2.ko -j1 KBUILD_MODPOST_WARN=1

echo "=== 6. 输出与 vermagic ==="
find drivers/media/i2c -name "gc05a2.ko" -exec ls -l {} \;
find drivers/media/i2c -name "gc05a2.ko" -exec sh -c 'strings "$1" | grep -m1 vermagic' _ {} \;
cp -f drivers/media/i2c/gc05a2.ko /userdisk/gc05a2build/gc05a2_720p.ko
ls -l /userdisk/gc05a2build/gc05a2_720p.ko
echo BUILD_DONE
