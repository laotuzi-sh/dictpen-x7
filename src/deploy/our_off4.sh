#!/bin/sh
F=/userdisk/kbuild/our_usb_dis.txt
echo "== PROBE2 PROLOGUE =="
sed -n '4198,4250p' "$F"
echo "== REGION 3c80-3cd0 =="
grep -n -A40 '0000000000003c80' "$F" | head -45
echo "== END =="
