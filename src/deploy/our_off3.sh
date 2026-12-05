#!/bin/sh
F=/userdisk/kbuild/our_usb_dis.txt
echo "== LINES 5240-5310 =="
sed -n '5240,5310p' "$F"
echo "== SYMBOL TABLE probe =="
grep -n '<usb_stor_probe1>:\|<usb_stor_probe2>:\|<usb_stor_scan_dwork>:' "$F"
echo "== END =="
