#!/bin/sh
echo "== find mpp headers/pkgconfig =="
find /usr /oem /opt /root /userdata -name "mpp_frame.h" -o -name "rk_mpi.h" -o -name "*mpp*.pc" 2>/dev/null | head -20
echo "== /oem tree (top) =="
ls /oem 2>/dev/null
ls /oem/YoudaoDictPen/output 2>/dev/null | head
echo "== output/libs =="
ls /oem/YoudaoDictPen/output/libs 2>/dev/null | head -40
echo "== video4linux names =="
for d in /sys/class/video4linux/video*; do printf "%s=%s\n" "$(basename $d)" "$(cat $d/name 2>/dev/null)"; done | head -40
echo "== rockaa_capt help =="
timeout 5 /usr/bin/rockaa_capt --help 2>&1 | head -30
echo "== rockaa_capt strings2 =="
strings /usr/bin/rockaa_capt | grep -E "^-[a-zA-Z]|OPTION|device|count|save|dir" | head -30
echo "== udev/rc scripts mentioning mpp =="
grep -rl "mpp_service" /etc /usr/bin 2>/dev/null | head
