#!/bin/sh
# 持久化 WiFi 参数：关闭省电、设置国家码 CN
C=/userdata/cfg/wpa_supplicant.conf
cp -f "$C" "$C.bak.wifi_tune"
cp -f "$C" /tmp/wpa.orig

if grep -q '^power_save=' /tmp/wpa.orig; then
    cp -f /tmp/wpa.orig "$C"
else
    awk 'NR==2{print "power_save=0"} {print}' /tmp/wpa.orig > "$C"
fi

if grep -q '^country=' "$C"; then
    :
else
    awk 'NR==2{print "country=CN"} {print}' "$C" > /tmp/wpa.new
    cp -f /tmp/wpa.new "$C"
fi
chmod 600 "$C"
echo "=== head ==="
head -6 "$C"

wpa_cli -i wlan0 reconfigure
sleep 8
echo "=== reg ==="
iw reg get | head -4
echo "=== power ==="
iw dev wlan0 get power_save
iwconfig wlan0 2>/dev/null | grep Tx-Power
echo "=== link ==="
iw dev wlan0 link | head -6
