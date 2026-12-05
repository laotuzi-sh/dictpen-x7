#!/bin/sh
echo "=== runDictPen ==="
cat /usr/bin/runDictPen 2>/dev/null
echo "=== runCapFrame ==="
cat /usr/bin/runCapFrame 2>/dev/null
echo "=== OEM ==="
ls -l /oem 2>/dev/null | head -12
echo "=== LVOEM ==="
ls -l /usr/local 2>/dev/null | head -8
echo "=== WHO LINKS LVGL ==="
for b in /oem/* /oem/*/* /usr/bin/miniapp /usr/bin/CaptureFrame; do
  [ -f "$b" ] || continue
  if strings "$b" 2>/dev/null | grep -q "lv_" ; then echo "LVGL-ish: $b"; fi
done 2>/dev/null | head -10
echo "=== DONE ==="
