#!/bin/sh
# 第十一轮：补 scsi_request.h，重建并整体重载
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
grep -q "scsi/scsi_request.h" drivers/scsi/scsi_common.c || sed -i "/#include <linux\/blkdev.h>/a #include <scsi/scsi_request.h>" drivers/scsi/scsi_common.c
sed -n "358,364p" drivers/scsi/scsi_common.c
make -j2 M=drivers/scsi modules >/tmp/b11_scsi.log 2>&1 && echo SCSI_OK || { echo SCSI_FAIL; tail -25 /tmp/b11_scsi.log; exit 1; }
nm -g drivers/scsi/scsi_common.ko | grep -E "scsi_req_init|sg_scsi_ioctl|scsi_command_size_tbl"
'
echo "=== DEPLOY ==="
cp -f /userdisk/kbuild/linux-5.10.160/drivers/scsi/scsi_common.ko /userdisk/usbmods/
sync
D=/userdisk/usbmods
echo "=== UNLOAD_ALL ==="
for m in vfat fat exfat nls_cp437 sd_mod scsi_mod scsi_common sg_pool; do
  if grep -q "^$m " /proc/modules; then rmmod $m && echo "RMMOD $m"; fi
done
echo "=== LOAD ==="
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 fat vfat exfat usb-storage; do
  if insmod $D/$m.ko 2>/tmp/e11_$m; then
    echo "LOADED $m"
  else
    echo "FAILED $m"
    cat /tmp/e11_$m
    dmesg | tail -4
  fi
done
echo "=== MODULES ==="
grep -E "^(sg_pool|scsi_common|scsi_mod|sd_mod|nls_cp437|fat|vfat|exfat|usb_storage) " /proc/modules
echo "=== FILESYSTEMS ==="
cat /proc/filesystems
echo "=== SCSI_HOST ==="
ls /sys/class/scsi_host 2>/dev/null && cat /sys/class/scsi_host/*/proc_name 2>/dev/null || echo no-scsi-host-class
echo "=== DMESG_TAIL ==="
dmesg | tail -12
