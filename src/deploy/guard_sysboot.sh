#!/bin/sh
F=/userdisk/skip_re/sysboot.sh
cp -f "$F" "$F.bak.guard"
if ! grep -q 'USB_GUARD' "$F"; then
  sed -i 's|^\[ -f /userdisk/kbuild/usbmods_load.sh \] && sh /userdisk/kbuild/usbmods_load.sh$|# USB_GUARD: 有 USB 大容量设备在位时先不加载，避免 probe 崩溃循环\nif [ -f /userdisk/kbuild/usbmods_load.sh ] \&\& ! grep -q 08 /sys/bus/usb/devices/*/bInterfaceClass 2>/dev/null; then sh /userdisk/kbuild/usbmods_load.sh; fi|' "$F"
fi
echo "== PATCHED =="
grep -n -A2 -B2 'USB_GUARD' "$F"
echo "== VERIFY SH =="
sh -n "$F" && echo SH_SYNTAX_OK
