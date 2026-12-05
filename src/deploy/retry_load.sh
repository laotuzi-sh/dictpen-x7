#!/bin/sh
echo "=== MEM ==="
free
echo "=== DMESG FAT ==="
dmesg | grep -iE "fat|module" | tail -20
echo "=== DROP ==="
echo 3 > /proc/sys/vm/drop_caches
sync
free
echo "=== RETRY FAT ==="
insmod /userdisk/usbmods/fat.ko 2>&1 && echo FAT_OK || echo FAT_FAIL
echo "=== RETRY VFAT ==="
insmod /userdisk/usbmods/vfat.ko 2>&1 && echo VFAT_OK || echo VFAT_FAIL
echo "=== RETRY USB-STORAGE ==="
insmod /userdisk/usbmods/usb-storage.ko 2>&1 && echo USBST_OK || echo USBST_FAIL
echo "=== MODULES ==="
grep -E "fat|vfat|usb_storage|scsi" /proc/modules
echo "=== FS ==="
cat /proc/filesystems
echo "=== DMESG TAIL ==="
dmesg | tail -25
