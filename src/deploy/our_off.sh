#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/userdisk
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
chroot $ROOT /bin/sh -c 'export PATH=/usr/bin:/bin:/usr/sbin:/sbin; objdump -dr /userdisk/usbmods/usb-storage.ko > /userdisk/kbuild/our_usb_dis.txt 2>&1; echo RC=$?'
sync
echo "== init_timer_key refs =="
grep -n -B12 -A4 'bl.*init_timer_key' /userdisk/kbuild/our_usb_dis.txt | head -70
echo "== queue_delayed_work refs =="
grep -n -B14 -A4 'bl.*queue_delayed_work' /userdisk/kbuild/our_usb_dis.txt | head -80
echo "== END =="
