#!/bin/sh
# 部署并分步加载存储模块
D=/userdisk/usbmods
SRC=/userdisk/kbuild/linux-5.10.160
mkdir -p $D
cp -f $SRC/drivers/scsi/scsi_common.ko $D/
cp -f $SRC/drivers/scsi/scsi_mod.ko $D/
cp -f $SRC/drivers/scsi/sd_mod.ko $D/
cp -f $SRC/lib/sg_pool.ko $D/
cp -f $SRC/fs/nls/nls_cp437.ko $D/
cp -f $SRC/fs/fat/fat.ko $D/
cp -f $SRC/fs/fat/vfat.ko $D/
cp -f $SRC/fs/exfat/exfat.ko $D/
cp -f $SRC/drivers/usb/storage/usb-storage.ko $D/
cp -f $SRC/drivers/usb/storage/uas.ko $D/ 2>/dev/null
sync

echo === FILES ===
ls -l $D/*.ko
echo === VERMAGIC ===
for k in $D/*.ko; do echo "$(basename $k): $(strings $k | grep -m1 vermagic)"; done
echo === EXPORT_CHECK ===
nm -g $D/scsi_common.ko 2>/dev/null | grep -E "scsi_command_size_tbl|scsi_normalize_sense|scsi_device_type|scsilun_to_int"
echo === LOAD ===
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 fat vfat exfat usb-storage; do
  if [ -f $D/$m.ko ]; then
    if insmod $D/$m.ko 2>/tmp/ins_$m.err; then
      echo "LOADED $m"
    else
      echo "FAILED $m"
      cat /tmp/ins_$m.err
      dmesg | tail -4
    fi
  else
    echo "MISSING $m.ko"
  fi
done
echo === MODULES ===
cat /proc/modules
echo === FILESYSTEMS ===
cat /proc/filesystems
echo === SCSI_HOST ===
ls /sys/class/scsi_host 2>/dev/null || echo no-scsi-host-class
echo === PARTITIONS ===
cat /proc/partitions
echo === DMESG ===
dmesg | tail -25
