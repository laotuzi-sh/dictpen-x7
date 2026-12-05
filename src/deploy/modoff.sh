#!/bin/sh
KD=/userdisk/kbuild/linux-5.10.160
OUT=/userdisk/diag/modoff.txt
{
echo "== block_device location =="
grep -rn "^struct block_device {" $KD/include/linux/ | head
F=$(grep -rl "^struct block_device {" $KD/include/linux/ | head -1)
echo "FILE=$F"
sed -n '/^struct block_device {/,/^};/p' "$F"
echo "== CONFIG_SYSFS =="
grep -E "^CONFIG_SYSFS=" $KD/include/config/auto.conf
echo "== sd_mod.ko bd_disk access (expect ldr [x0,#128]) =="
chroot /userdisk/alpine/root /usr/bin/objdump -dr /userdisk/usbmods/sd_mod.ko 2>/dev/null | grep -n -E "ldr[[:space:]]+x[0-9]+, \[x[0-9]+, #(128|136)\]" | head -20
echo "== sd_open symbol =="
chroot /userdisk/alpine/root /usr/bin/objdump -d /userdisk/usbmods/sd_mod.ko 2>/dev/null | grep -E "<sd_open>:|<sd_ioctl>:|<sd_probe>:" 
echo "== __device_add_disk queue offset =="
grep -n -E "ldr[[:space:]]+x[0-9]+, \[x[0-9]+, #(936|944|952)\]" /userdisk/diag/genhd_offsets2.txt | head -20
} > $OUT 2>&1
sync
cat $OUT
