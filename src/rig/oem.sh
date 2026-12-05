#!/bin/sh
echo "=== OUTPUT DIR ==="
ls -l /oem/YoudaoDictPen/output 2>/dev/null | head -20
echo "=== LIBS ==="
ls /oem/YoudaoDictPen/output/libs 2>/dev/null | head -20
echo "=== JSAPIS ==="
ls /etc/miniapp/jsapis 2>/dev/null | head -20
echo "=== APP PACKAGES ==="
find /oem/YoudaoDictPen/output -maxdepth 2 -type d 2>/dev/null | head -20
echo "=== ALBUM/PIC REFERENCES ==="
find /oem/YoudaoDictPen/output /etc/miniapp -maxdepth 3 -type f 2>/dev/null | head -30
echo "=== DONE ==="
