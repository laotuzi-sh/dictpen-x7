#!/bin/sh
# 第六轮：补 GPL 许可、VFS 命名空间导入、清理 0 字节残件，重编并加载
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

chroot $ROOT /bin/sh -c '
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64

echo === PATCH_LICENSE ===
grep -q "MODULE_LICENSE" drivers/scsi/scsi_common.c || echo "MODULE_LICENSE(\"GPL\");" >> drivers/scsi/scsi_common.c
grep -q "MODULE_LICENSE" lib/sg_pool.c || echo "MODULE_LICENSE(\"GPL\");" >> lib/sg_pool.c
tail -1 drivers/scsi/scsi_common.c
tail -1 lib/sg_pool.c

echo === PATCH_NS ===
for f in fs/fat/inode.c fs/fat/namei_vfat.c fs/exfat/super.c; do
  if ! grep -q "VFS_internal_I_am_really_a_filesystem_and_am_NOT_a_driver" $f; then
    echo "" >> $f
    echo "MODULE_IMPORT_NS(VFS_internal_I_am_really_a_filesystem_and_am_NOT_a_driver);" >> $f
  fi
  echo "$f OK"
done

echo === FIX_ZERO_OBJ ===
rm -f drivers/usb/storage/usual-tables.o

echo === BUILD_SCSI ===
if make -j2 M=drivers/scsi modules >/tmp/b6_scsi.log 2>&1; then echo SCSI_OK; else echo SCSI_FAIL; tail -20 /tmp/b6_scsi.log; fi
echo === BUILD_LIB ===
if make -j2 M=lib modules >/tmp/b6_lib.log 2>&1; then echo LIB_OK; else echo LIB_FAIL; tail -20 /tmp/b6_lib.log; fi
echo === BUILD_FAT ===
if make -j2 M=fs/fat modules >/tmp/b6_fat.log 2>&1; then echo FAT_OK; else echo FAT_FAIL; tail -20 /tmp/b6_fat.log; fi
echo === BUILD_EXFAT ===
if make -j2 M=fs/exfat modules >/tmp/b6_exfat.log 2>&1; then echo EXFAT_OK; else echo EXFAT_FAIL; tail -20 /tmp/b6_exfat.log; fi
echo === BUILD_USBSTOR ===
if make -j1 M=drivers/usb/storage modules >/tmp/b6_usbstor.log 2>&1; then echo USBSTOR_OK; else echo USBSTOR_FAIL; tail -25 /tmp/b6_usbstor.log; fi

echo === ARTIFACTS ===
ls -l drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko lib/sg_pool.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko drivers/usb/storage/usual-tables.o 2>/dev/null
'

echo === DEPLOY ===
D=/userdisk/usbmods
SRC=/userdisk/kbuild/linux-5.10.160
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
      dmesg | tail -5
    fi
  else
    echo "MISSING $m.ko"
  fi
done

echo === MODULES ===
grep -E "^(sg_pool|scsi_common|scsi_mod|sd_mod|nls_cp437|fat|vfat|exfat|usb_storage) " /proc/modules
echo === FILESYSTEMS ===
cat /proc/filesystems
echo === SCSI_HOST ===
ls /sys/class/scsi_host 2>/dev/null || echo no-scsi-host-class
echo === DMESG_TAIL ===
dmesg | tail -20
echo "=== FIX6 DONE ==="
