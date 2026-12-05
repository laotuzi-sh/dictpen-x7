#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp $ROOT/userdisk
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
echo "== MOUNTED =="
grep " $ROOT/userdisk " /proc/mounts
ls -l $ROOT/userdisk/kbuild/Image.boot_b || { echo NOIMAGE; exit 9; }
chroot $ROOT /bin/sh -c 'export PATH=/usr/bin:/bin:/usr/sbin:/sbin; objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc008139580 --stop-address=0xffffffc008139700 /userdisk/kbuild/Image.boot_b > /userdisk/kbuild/dis_b1.txt 2>&1; echo "RC=$?"'
sync
echo "== FILE =="
ls -l /userdisk/kbuild/dis_b1.txt
head -80 /userdisk/kbuild/dis_b1.txt
echo "== END =="
