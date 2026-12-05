#!/bin/sh
# 第八轮：部署并重新加载全部模块
D=/userdisk/usbmods
SRC=/userdisk/kbuild/linux-5.10.160
mkdir -p $D
cp -f $SRC/drivers/scsi/scsi_common.ko $D/
cp -f $SRC/drivers/scsi/scsi_mod.ko $D/
cp -f $SRC/drivers/scsi/sd_mod.ko $D/
cp -f $SRC/lib/sg_pool.ko $D/
cp -f $SRC/fs/fat/fat.ko $D/
cp -f $SRC/fs/fat/vfat.ko $D/
cp -f $SRC/fs/exfat/exfat.ko $D/
cp -f $SRC/fs/nls/nls_cp437.ko $D/
cp -f $SRC/drivers/usb/storage/usb-storage.ko $D/
sync

echo === UNLOAD_OLD ===
for m in nls_cp437 scsi_common sg_pool; do
  if grep -q "^$m " /proc/modules; then rmmod $m && echo "RMMOD $m"; fi
done

echo === LOAD ===
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 fat vfat exfat usb-storage; do
  if [ -f $D/$m.ko ]; then
    if insmod $D/$m.ko 2>/tmp/e_$m; then
      echo "LOADED $m"
    else
      echo "FAILED $m"
      cat /tmp/e_$m
      dmesg | tail -4
    fi
  else
    echo "MISSING $m.ko"
  fi
done

echo === MODULES ===
grep -E "^(sg_pool|scsi_common|scsi_mod|sd_mod|nls_cp437|fat|vfat|exfat|usb_storage) " /proc/modules
echo === FILESYSTEMS ===
grep -E "vfat|exfat|fat" /proc/filesystems || echo "no fat/exfat registered"
echo === SCSI_HOST ===
ls /sys/class/scsi_host 2>/dev/null || echo no-scsi-host-class
echo === DMESG_TAIL ===
dmesg | tail -15
