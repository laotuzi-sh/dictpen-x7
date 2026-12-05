#!/bin/sh
# wifi_restore.sh - 从上週弱网脚本状态恢复到强网档
# 对应 weak_on.sh 的反向操作：清除 6Mbps 限速、关闭省电、恢复自动功率
D=/userdisk/cam
LOG=$D/wifi_restore.log
exec >> "$LOG" 2>&1
echo "===== $(date) ====="

if ! ip link show wlan0 >/dev/null 2>&1; then
    echo "wlan0 not found"
    exit 1
fi

# 清除 weak_on.sh 设置的固定 6Mbps 速率
iw dev wlan0 set bitrates
# 关闭省电（weak_on.sh 会打开）
iw dev wlan0 set power_save off
# 恢复自动发射功率（weak_on.sh 会压到 3dBm）
iw dev wlan0 set txpower auto

# 动态按 SSID 找网络 id，避免重启后 id 重新编号
ID24=$(wpa_cli -i wlan0 list_networks 2>/dev/null | awk -F'\t' '$2=="<WIFI_SSID>"{print $1; exit}')
if [ -n "$ID24" ]; then
    # <WIFI_SSID> 实际在 2422 MHz，旧配置的 2457 会导致扫不到
    wpa_cli -i wlan0 set_network "$ID24" scan_freq 2422 >/dev/null 2>&1
fi

# 删除占位网络 SSID/PASSWORD（如果存在）
BAD=$(wpa_cli -i wlan0 list_networks 2>/dev/null | awk -F'\t' '$2=="SSID"{print $1; exit}')
if [ -n "$BAD" ]; then
    wpa_cli -i wlan0 remove_network "$BAD" >/dev/null 2>&1
fi
wpa_cli -i wlan0 save_config >/dev/null 2>&1

echo -n "power_save: "; iw dev wlan0 get power_save
iwconfig wlan0 2>/dev/null | grep Tx-Power
iw dev wlan0 link | head -6
