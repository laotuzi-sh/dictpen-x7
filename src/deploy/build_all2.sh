#!/bin/sh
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
run() {
  d=$1; shift
  echo "=== $d ==="
  make -j2 M=$d obj-m="$*" modules >/tmp/b2.log 2>&1 && echo OK || { echo FAIL; tail -30 /tmp/b2.log; RC=1; }
}
run lib sg_pool.o
run drivers/scsi scsi_common.o scsi_mod.o sd_mod.o
run fs/fat fat.o vfat.o
run fs/exfat exfat.o
run fs/nls nls_cp437.o
run drivers/usb/storage usb-storage.o
echo BUILD2_RC=$RC
'
mkdir -p /userdisk/usbmods
for f in lib/sg_pool.ko drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko; do
  p=$KD/$f
  [ -f "$p" ] && cp -f "$p" /userdisk/usbmods/ && echo "COPIED $f" || echo "MISSING $f"
done
ls -l /userdisk/usbmods/
