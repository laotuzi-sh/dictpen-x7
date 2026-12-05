#!/bin/sh
echo "== VERSION =="
cat /proc/version
echo "== STEXT =="
grep -E ' (_stext|_etext)$' /proc/kallsyms
echo "== SYMS =="
grep -E ' (__queue_delayed_work|queue_delayed_work_on|add_timer_on|__queue_work|process_one_work)$' /proc/kallsyms
echo "== IMAGE STRINGS =="
strings /userdisk/kbuild/Image.boot_a 2>/dev/null | grep -m3 -E 'Linux version 5\.10\.160'
echo "== BOOT SLOT =="
cat /proc/cmdline
echo "== DONE =="
