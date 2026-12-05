#!/bin/sh
OUT=/userdisk/diag/find_bl.txt
{
echo "== search bl elevator_init_mq (word 097fb10e) in Image.boot_b =="
od -A d -t x4 -v /userdisk/kbuild/Image.boot_b 2>/dev/null | grep -m 10 '097fb10e'
echo "== search in Image.boot_a =="
od -A d -t x4 -v /userdisk/kbuild/Image.boot_a 2>/dev/null | grep -m 10 '097fb10e'
echo "== head of Image.boot_b =="
od -A d -t x4 -v /userdisk/kbuild/Image.boot_b 2>/dev/null | head -6
echo "== kallsyms _text/_stext =="
grep -w -E '_text|_stext' /proc/kallsyms | head -5
} > $OUT 2>&1
sync
cat $OUT
