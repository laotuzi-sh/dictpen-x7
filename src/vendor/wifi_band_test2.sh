#!/bin/sh
# 修正 2.4G scan_freq 后重测；120 秒强制切回 5G
LOG=/userdisk/diag/wifi_band_test2.log
CFG=/userdata/cfg/wpa_supplicant.conf
mkdir -p /userdisk/diag
exec >> "$LOG" 2>&1

cp -f "$CFG" "$CFG.bak.20261128"
# <WIFI_SSID> 实际在 2422 MHz，原配置 scan_freq=2457 导致扫不到
wpa_cli -i wlan0 set_network 1 scan_freq 2422
wpa_cli -i wlan0 save_config

(sleep 120; wpa_cli -i wlan0 select_network 2) >/dev/null 2>&1 &

run_test() {
    echo "===== $1 $(date) ====="
    iw dev wlan0 link
    iw dev wlan0 station dump | grep -E "signal|tx retries|tx failed|expected throughput|tx bitrate|rx bitrate"
    ping -c 20 -W 1 <LAN_IP> | tail -2
    curl -s -o /dev/null -w "cloudflare bytes=%{size_download} speed=%{speed_download}B/s time=%{time_total}s\n" \
        --max-time 20 "http://speed.cloudflare.com/__down?bytes=10000000"
}

echo "########## start $(date) ##########"
run_test "5G_before"

wpa_cli -i wlan0 select_network 1
i=0
while [ $i -lt 25 ]; do
    if wpa_cli -i wlan0 status | grep -q "wpa_state=COMPLETED"; then break; fi
    sleep 1
    i=$((i + 1))
done
sleep 3
run_test "2.4G_fixed"

wpa_cli -i wlan0 select_network 2
i=0
while [ $i -lt 25 ]; do
    if wpa_cli -i wlan0 status | grep -q "wpa_state=COMPLETED"; then break; fi
    sleep 1
    i=$((i + 1))
done
sleep 3
run_test "5G_after"
echo "########## done $(date) ##########"
