#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/userdisk
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
chroot $ROOT /bin/sh -c '
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
echo "===== VENDOR device_add_disk ====="
objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc0082e1584 --stop-address=0xffffffc0082e17c0 /userdisk/kbuild/Image.boot_b 2>&1 | head -90
echo "===== OUR sd_probe (disk_name/sprintf) ====="
objdump -dr /userdisk/usbmods/sd_mod.ko > /userdisk/kbuild/sd_dis.txt 2>&1
grep -n "sd%c" /userdisk/kbuild/sd_dis.txt | head -10
grep -n "<sd_probe>:" /userdisk/kbuild/sd_dis.txt
'
echo "== END =="
