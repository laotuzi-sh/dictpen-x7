#!/bin/sh
# 弱网优化：关闭 Wi-Fi 省电 + 调整 TCP 栈参数 + DNS 收敛（幂等，可重复执行）
LOG=/userdisk/net/netopt.log
mkdir -p /userdisk/net
SSID=$(iw dev wlan0 link 2>/dev/null | sed -n 's/.*SSID: //p')
{
  echo "[$(date '+%F %T')] apply ssid=${SSID:-none}"
  iw dev wlan0 set power_save off 2>&1
  for kv in \
    net.ipv4.tcp_slow_start_after_idle=0 \
    net.ipv4.tcp_mtu_probing=1 \
    net.ipv4.tcp_fastopen=3 \
    net.ipv4.tcp_notsent_lowat=131072 \
    net.ipv4.tcp_syn_retries=3 \
    net.ipv4.tcp_retries2=8 \
    net.ipv4.tcp_fin_timeout=30 \
    net.core.rmem_max=4194304 \
    net.core.wmem_max=4194304 \
    net.core.netdev_max_backlog=2000 \
    net.core.somaxconn=1024 \
    "net.ipv4.tcp_rmem=4096 87380 4194304" \
    "net.ipv4.tcp_wmem=4096 65536 4194304"; do
    sysctl -w "$kv" 2>&1 | tail -1
  done
  # DNS: /etc/resolv.conf 是指向 /tmp/resolv.conf 的符号链接。
  # 只做两件事：1) 没有 nameserver 时用网关兜底；2) 无超时选项时追加。
  # 不再 bind-mount，避免 DHCP 写入被遮挡导致 DNS 全空。
  if [ -f /etc/resolv.conf ]; then
    umount /etc/resolv.conf 2>/dev/null
    NS=$(grep -c '^nameserver' /etc/resolv.conf 2>/dev/null)
    if [ "$NS" = "0" ]; then
      GW=$(ip route 2>/dev/null | awk '/^default/ {print $3; exit}')
      if [ -n "$GW" ]; then
        printf 'nameserver %s\nnameserver 223.5.5.5\n' "$GW" > /etc/resolv.conf
        echo "dns fallback via gateway $GW"
      fi
    fi
    grep -q '^options' /etc/resolv.conf 2>/dev/null || echo "options timeout:1 attempts:2" >> /etc/resolv.conf
    echo "dns nameservers=$(grep -c '^nameserver' /etc/resolv.conf)"
  fi
  echo "[$(date '+%F %T')] done power_save=$(iw dev wlan0 get power_save 2>&1)"
} >> "$LOG" 2>&1
