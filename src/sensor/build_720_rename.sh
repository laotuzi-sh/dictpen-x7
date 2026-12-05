#!/bin/sh
# 在词典笔 Alpine chroot 内构建“并行动驱动” gc05a2_720.ko
# 目的：不卸载原 gc05a2 模块（其 refcnt 被内核内部引用钉住），
#       用一个 driver name 不同、of_match 相同的模块绑定当前已解绑的 i2c 设备。
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
K=/userdisk/gc05a2build/kernel-develop-5.10
cd "$K"
MK="make ARCH=arm64 CROSS_COMPILE= CC=gcc HOSTCC=gcc LD=ld AR=ar NM=nm OBJCOPY=objcopy OBJDUMP=objdump STRIP=strip"

echo "=== 1. 复制源码并改 driver name ==="
cp -f /userdisk/gc05a2build/gc05a2_720p.c drivers/media/i2c/gc05a2_720.c
sed -i 's/\.name = GC05A2_NAME,/.name = "gc05a2_720",/' drivers/media/i2c/gc05a2_720.c
grep -n '\.name = ' drivers/media/i2c/gc05a2_720.c | tail -n 3

echo "=== 2. 确保 Makefile 有 obj-m ==="
if ! grep -q 'gc05a2_720\.o' drivers/media/i2c/Makefile; then
    echo 'obj-m += gc05a2_720.o' >> drivers/media/i2c/Makefile
fi
grep -n 'gc05a2_720' drivers/media/i2c/Makefile

echo "=== 3. 编译 ==="
$MK M=drivers/media/i2c gc05a2_720.ko -j1 KBUILD_MODPOST_WARN=1

echo "=== 4. 输出与 vermagic ==="
ls -l drivers/media/i2c/gc05a2_720.ko
strings drivers/media/i2c/gc05a2_720.ko | grep -m1 vermagic
cp -f drivers/media/i2c/gc05a2_720.ko /userdisk/gc05a2build/gc05a2_720_renamed.ko
ls -l /userdisk/gc05a2build/gc05a2_720_renamed.ko
echo BUILD720_DONE
