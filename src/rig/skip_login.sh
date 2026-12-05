#!/bin/sh

# 用户添加：开机恢复 ADB 免密标记、确保 ADB 通道可用、启动 SSH、应用并守护网络优化

touch /tmp/.adb_auth_verified
chmod 666 /tmp/.adb_auth_verified
touch /userdata/.adb_auth_verified
chmod 666 /userdata/.adb_auth_verified

pidof adbd >/dev/null 2>&1 || /usr/bin/adbd &

G=/sys/kernel/config/usb_gadget/rockchip
C=$(ls -d $G/configs/* 2>/dev/null | head -1)
ADDED=0
if [ -n "$C" ] && [ ! -e "$C/f2" ] && [ -d "$G/functions/ffs.adb" ]; then
  ln -s ../../functions/ffs.adb "$C/f2" && ADDED=1
fi
if [ "$ADDED" = "1" ] && [ -e /sys/class/udc/fe500000.usb ]; then
  echo "" > "$G/UDC" 2>/dev/null
  sleep 1
  echo fe500000.usb > "$G/UDC" 2>/dev/null
fi

mkdir -p /run/sshd
if [ -f /userdisk/ssh/sshd_config ]; then
  /sbin/sshd -f /userdisk/ssh/sshd_config
fi

if [ -x /userdisk/net/netopt.sh ]; then
  sh /userdisk/net/netopt.sh
fi

pgrep -f netwatch.sh >/dev/null 2>&1 || setsid sh /userdisk/net/netwatch.sh < /dev/null > /dev/null 2>&1 &

# 诊断采集：monwatch 守护 + monitor 采集（掉线/重启后自动恢复）
if [ -x /userdisk/diag/monwatch.sh ]; then
  pgrep -f "monwa[t]ch\.sh" >/dev/null 2>&1 || setsid sh /userdisk/diag/monwatch.sh < /dev/null > /dev/null 2>&1 &
fi

mkdir -p /userdisk/diag
echo "$(date) skip_login hook: adb + sshd + netopt" >> /userdisk/diag/boot.log

sh /userdisk/cam/boot.sh
exit 0
