#!/bin/sh
echo "== model =="
cat /proc/device-tree/model 2>/dev/null; echo
echo "== dt nodes =="
ls /proc/device-tree | grep -iE "vepu|venc|rkvdec|vdec|video|jpeg|iep|rga|mpp" 
echo "== soc nodes =="
ls /proc/device-tree/soc* 2>/dev/null | grep -iE "vepu|venc|rkvdec|vdec|jpeg" 
echo "== interrupts =="
grep -iE "vepu|venc|rkvdec|jpeg" /proc/interrupts
echo "== devfreq =="
ls /sys/class/devfreq 2>/dev/null
echo "== debugfs mpp =="
ls /sys/kernel/debug/mpp_service 2>/dev/null; ls /sys/kernel/debug 2>/dev/null | grep -i mpp
echo "== dmesg enc =="
dmesg | grep -iE "vepu|rkvenc|encoder|jpeg" | tail -15
echo "== mpp lib enc symbols =="
strings /usr/lib/librockchip_mpp.so.0 | grep -E "mpp_enc_init|vepu|VEPU" | head -10
