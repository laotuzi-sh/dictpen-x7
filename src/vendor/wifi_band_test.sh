#!/bin/sh
# WiFi 2.4G/5G 质量对比；后台运行，90 秒强制切回 5G
LOG=/userdisk/diag/wifi_band_test.log
mkdir -p /userdisk/diag
exec >> "$LOG" 2>&1

# 看门狗：无论测试是否卡住，90 秒后切回 5G (network id=2)
(sleep 90; wpa_cli -i wlan0 select_network 2) >/dev/null 2>&1 &

run_test() {
    echo "===== $1 $(date) ====="
    iw dev wlan0 link
    iw dev wlan0 station dump | grep -E "signal|tx retries|tx failed|expected throughput|tx bitrate|rx bitrate"
    ping -c 20 -W 1 <LAN_IP> | tail -2
    curl -s -o /dev/null -w "cloudflare bytes=%{size_download} speed=%{speed_download}B/s time=%{time_total}s\n" \
        --max-time 20 "http://speed.cloudflare.com/__down?bytes=10000000"
}

echo "########## start $(date) ##########"
run_test "5G_baseline"

wpa_cli -i wlan0 select_network 1
i=0
while [ $i -lt 20 ]; do
    if wpa_cli -i wlan0 status | grep -q "wpa_state=COMPLETED"; then break; fi
    sleep 1
    i=$((i + 1))
done
sleep 2
run_test "2.4G"

wpa_cli -i wlan0 select_network 2
i=0
while [ $i -lt 20 ]; do
    if wpa_cli -i wlan0 status | grep -q "wpa_state=COMPLETED"; then break; fi
    sleep 1
    i=$((i + 1))
done
sleep 2
run_test "5G_restored"
echo "########## done $(date) ##########"
