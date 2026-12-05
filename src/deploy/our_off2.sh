#!/bin/sh
F=/userdisk/kbuild/our_usb_dis.txt
echo "== PROBE2 START =="
grep -n '<usb_stor_probe2>:' "$F"
echo "== ALL init_timer_key CONTEXT =="
grep -n -B6 'bl.*init_timer_key' "$F" | grep -E 'add\s+x0|init_timer_key|^[0-9]+-' | head -60
echo "== SEARCH 0x1c0 =="
grep -n '#0x1c0' "$F" | head -20
echo "== END =="
