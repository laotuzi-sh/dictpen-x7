#!/bin/sh
ROOT=/userdisk/alpine/root
echo "== HOST VIEW =="
ls -l $ROOT/userdisk/kbuild/Image.boot_b 2>&1
ls -ld $ROOT/userdisk/kbuild 2>&1
echo "== MOUNT =="
grep -c " $ROOT/userdisk " /proc/mounts
echo "== CHROOT LS =="
chroot $ROOT /bin/sh -c 'ls -l /userdisk/kbuild/Image.boot_b; echo RC=$?; echo TEST > /tmp/chk.txt; echo WRC=$?'
echo "== HOST READ /tmp/chk.txt =="
cat /tmp/chk.txt 2>&1
rm -f /tmp/chk.txt
echo "== END =="
