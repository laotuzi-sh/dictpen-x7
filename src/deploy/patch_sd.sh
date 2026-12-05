#!/bin/sh
D=/userdisk/kbuild/linux-5.10.160/drivers/scsi
cp -f $D/sd.c $D/sd.c.bak.sdev
grep -n 'sdkp->dev.parent' $D/sd.c
sed -i 's/sdkp->dev.parent = get_device(dev);/sdkp->dev.parent = get_device(\&sdp->sdev_dev);/' $D/sd.c
grep -n 'sdkp->dev.parent' $D/sd.c
echo "== REBUILD =="
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp $ROOT/userdisk
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
chroot $ROOT /bin/sh -c 'export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; cd /userdisk/kbuild/linux-5.10.160; export ARCH=arm64; make -j2 M=drivers/scsi CONFIG_ZSTD_COMPRESS=n CONFIG_ZSTD_DECOMPRESS=n CONFIG_LZO_COMPRESS=n CONFIG_LZO_DECOMPRESS=n CONFIG_XZ_DEC=n modules >/tmp/sdrebuild.log 2>&1 && echo BUILD_OK || { echo BUILD_FAIL; tail -20 /tmp/sdrebuild.log; }'
cp -f $D/sd_mod.ko /userdisk/usbmods/sd_mod.ko
sync
ls -l /userdisk/usbmods/sd_mod.ko
echo "== DONE =="
