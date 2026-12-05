#!/bin/sh
# 全量构建 USB 存储所需模块（布局已对齐厂商内核）
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

KD=/userdisk/kbuild/linux-5.10.160
F=$KD/drivers/scsi/scsi_common.c
if ! grep -q scsi_verify_blk_ioctl "$F"; then
cat >> "$F" <<"EOF"

/* Vendor kernel lacks block/scsi_ioctl.c; provide harmless stubs. */
int scsi_verify_blk_ioctl(struct block_device *bdev, unsigned int cmd)
{
	return -ENOTTY;
}
EXPORT_SYMBOL(scsi_verify_blk_ioctl);

int scsi_cmd_blk_ioctl(struct block_device *bdev, fmode_t mode,
		       unsigned int cmd, void __user *arg)
{
	return -ENOTTY;
}
EXPORT_SYMBOL(scsi_cmd_blk_ioctl);
EOF
echo STUB_ADDED
else
echo STUB_EXISTS
fi

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
RC=0
for d in lib drivers/scsi fs/fat fs/exfat fs/nls drivers/usb/storage; do
  echo "=== BUILD $d ==="
  make -j1 M=$d modules >/tmp/b.log 2>&1 && echo OK || { echo FAIL; tail -25 /tmp/b.log; RC=1; }
done
echo BUILD_DONE_RC=$RC
'
mkdir -p /userdisk/usbmods
for f in /userdisk/kbuild/linux-5.10.160/lib/sg_pool.ko \
         /userdisk/kbuild/linux-5.10.160/drivers/scsi/scsi_common.ko \
         /userdisk/kbuild/linux-5.10.160/drivers/scsi/scsi_mod.ko \
         /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd_mod.ko \
         /userdisk/kbuild/linux-5.10.160/fs/fat/fat.ko \
         /userdisk/kbuild/linux-5.10.160/fs/fat/vfat.ko \
         /userdisk/kbuild/linux-5.10.160/fs/exfat/exfat.ko \
         /userdisk/kbuild/linux-5.10.160/fs/nls/nls_cp437.ko \
         /userdisk/kbuild/linux-5.10.160/drivers/usb/storage/usb-storage.ko ; do
  [ -f "$f" ] && cp -f "$f" /userdisk/usbmods/ && echo "COPIED $(basename $f)" || echo "MISSING $f"
done
ls -l /userdisk/usbmods/
