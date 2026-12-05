#!/bin/sh
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
OUT=/userdisk/diag/rq_off.txt
: > $OUT
for sym in blk_update_request blk_mq_start_request blk_mq_end_request __blk_mq_end_request blk_account_io_start blk_mq_submit_bio blk_mq_complete_request; do
  A=$(grep -E " $sym\$" /proc/kallsyms | head -1 | cut -d' ' -f1)
  echo "==== $sym @ $A ====" >> $OUT
  [ -z "$A" ] && continue
  AA=$((0x$A)); S=$(printf '0x%x' $AA); E=$(printf '0x%x' $((AA+0x300)))
  chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=$S --stop-address=$E $IMG 2>/dev/null | grep -E "(ldr|str|ldrh|strh|ldrb|strb)[[:space:]]" >> $OUT
done
sync
echo DONE
