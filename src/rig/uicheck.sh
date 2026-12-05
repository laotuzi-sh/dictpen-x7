#!/bin/sh
echo "=== INPUT DEVICES ==="
cat /proc/bus/input/devices 2>/dev/null | head -40
echo "=== DRM ==="
ls /sys/class/drm/ 2>/dev/null
for m in /sys/class/drm/card*/card*/modes; do echo "$m:"; head -3 "$m" 2>/dev/null; done
echo "=== UI LIBS ==="
ls /usr/lib/ 2>/dev/null | grep -iE "lvgl|qt|sdl|gtk|freetype|jpeg|png|drm|egl|gles" | head -25
echo "=== APP BINARIES ==="
ls /usr/bin/ 2>/dev/null | grep -iE "album|photo|gallery|image|view|pic|file|media" | head -20
echo "=== COMPILER ==="
which gcc cc clang make tcc 2>/dev/null
echo "=== IMAGES ON DISK ==="
find /userdisk /userdata -maxdepth 4 \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" \) 2>/dev/null | head -12
echo "=== HTTPD ==="
which httpd 2>/dev/null
echo "=== MINIAPP DIR ==="
ls /userdata/ 2>/dev/null | head -20
echo "=== DONE ==="
