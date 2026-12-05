#!/bin/sh
echo "=== LDD MINIAPP ==="
ldd /usr/bin/miniapp 2>/dev/null | head -25
echo "=== LVGL SYMBOLS IN MINIAPP ==="
strings /usr/bin/miniapp 2>/dev/null | grep -cE "^lv_[a-z_]+$"
echo "=== LVGL LIB EXPORTS ==="
strings /usr/lib/liblvgl.so 2>/dev/null | grep -E "^lv_(obj|img|scr|disp)_" | head -8
echo "=== URESOURCE ==="
ls /userdisk/uresource 2>/dev/null | head -10
find /userdisk/uresource -maxdepth 2 \( -name "*.js" -o -name "*.html" -o -name "*.json" -o -name "*.png" \) 2>/dev/null | head -12
echo "=== DONE ==="
