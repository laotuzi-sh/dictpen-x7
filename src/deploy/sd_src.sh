#!/bin/sh
D=/userdisk/kbuild/linux-5.10.160/drivers/scsi
echo "== CMDLINE SLOT =="
cat /proc/cmdline
echo "== scsi_sysfs sdev_dev =="
grep -n 'sdev_dev\|sdev_gendev\|dev_set_name' $D/scsi_sysfs.c | head -30
echo "== sd.c device_add/disk_name =="
grep -n 'device_add\|disk_name\|sd_format_disk_name\|sd_probe(' $D/sd.c | head -30
echo "== sd module device_add relocs =="
grep -n 'device_add_disk\|device_add$\|device_add@\|sd%c' /userdisk/kbuild/sd_dis.txt | head -20
echo "== sd strings =="
strings /userdisk/usbmods/sd_mod.ko | grep -E '^sd%|sda|disk_name' | head -10
echo "== END =="
