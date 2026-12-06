#!/bin/sh
# 受控 2.4G 测试：临时停 wifi-manager，测完恢复 5G 和 manager
LOG=/userdisk/diag/wifi_24_manual.log
mkdir -p /userdisk/diag
exec >> "$LOG" 2>&1

(sleep 90; wpa_cli -i wlan0 select_network 2; setsid /usr/bin/wifi-manager 1 >/dev/null 2>&1 &) >/dev/null 2>&1 &

echo "########## start $(date) ##########"
killall wifi-manager 2>/dev/null
sleep 2
echo -n "manager_after_kill="; pidof wifi-manager

wpa_cli -i wlan0 select_network 1
i=0
while [ $i -lt 15 ]; do
    st=$(wpa_cli -i wlan0 status | grep wpa_state)
    echo "t=$i $st"
    echo "$st" | grep -q COMPLETED && break
    sleep 1
    i=$((i + 1))
done

echo "===== link ====="
iw dev wlan0 link
echo "===== station ====="
iw dev wlan0 station dump | grep -E "signal|tx retries|tx failed|expected throughput|tx bitrate|rx bitrate"
echo "===== ping ====="
ping -c 20 -W 1 <LAN_IP> | tail -2
echo "===== speed ====="
curl -s -o /dev/null -w "bytes=%{size_download} speed=%{speed_download}B/s time=%{time_total}s\n" \
    --max-time 20 "http://speed.cloudflare.com/__down?bytes=10000000"

echo "===== restore 5G ====="
wpa_cli -i wlan0 select_network 2
i=0
while [ $i -lt 20 ]; do
    st=$(wpa_cli -i wlan0 status | grep wpa_state)
    echo "$st" | grep -q COMPLETED && break
    sleep 1
    i=$((i + 1))
done
setsid /usr/bin/wifi-manager 1 >/dev/null 2>&1 &
sleep 2
echo -n "manager_restored="; pidof wifi-manager
iw dev wlan0 link | head -6
echo "########## done $(date) ##########"
