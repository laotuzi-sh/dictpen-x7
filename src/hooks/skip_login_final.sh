#!/bin/sh

# 用户添加：开机恢复 ADB 免密标记、确保 ADB 通道可用、启动 SSH、应用并守护网络优化

touch /tmp/.adb_auth_verified
chmod 666 /tmp/.adb_auth_verified
touch /userdata/.adb_auth_verified
chmod 666 /userdata/.adb_auth_verified

G=/sys/kernel/config/usb_gadget/rockchip
C=$(ls -d $G/configs/* 2>/dev/null | head -1)

# 1) SSH 优先占住 2222（若 2222 被 adbd 占用，先释放再起 sshd）
mkdir -p /run/sshd
if [ -f /userdisk/ssh/sshd_config ]; then
  /sbin/sshd -f /userdisk/ssh/sshd_config
  sleep 1
  if ! grep -q ':08AE' /proc/net/tcp 2>/dev/null; then
    PIDS=$(pidof adbd)
    [ -n "$PIDS" ] && kill $PIDS 2>/dev/null
    sleep 1
    /sbin/sshd -f /userdisk/ssh/sshd_config
    sleep 1
  fi
fi

# 2) ADB 安全修复：禁用局域网 5555，仅保留 USB ADB
#    /etc/profile.d/adbd_tcp_port.sh 为 EROFS 只读，bind-mount 覆盖成冲突端口 2222
if [ -f /userdisk/net/adbd_tcp_port.sh ] && ! grep -q ' /etc/profile.d/adbd_tcp_port.sh ' /proc/mounts; then
  mount --bind /userdisk/net/adbd_tcp_port.sh /etc/profile.d/adbd_tcp_port.sh 2>/dev/null
fi

# 3) 确保 functionfs 与 ADB 功能存在
mkdir -p /dev/usb-ffs/adb
grep -q ' /dev/usb-ffs/adb ' /proc/mounts || mount -t functionfs adb /dev/usb-ffs/adb 2>/dev/null

ADDED=0
if [ -n "$C" ] && [ -d "$G/functions/ffs.adb" ]; then
  # 配置目录下的链接目标按“链接所在目录”解析，必须用 ../../functions/ffs.adb
  LINK="$C/f2"
  FOUND=0
  for l in "$C"/*; do
    [ -L "$l" ] || continue
    case "$(readlink "$l" 2>/dev/null)" in
      *functions/ffs.adb) FOUND=1; break ;;
    esac
  done
  if [ "$FOUND" = "0" ]; then
    # 清理悬空或错误目标的旧链接
    [ -L "$LINK" ] && rm -f "$LINK"
    ln -s ../../functions/ffs.adb "$LINK" 2>/dev/null && ADDED=1
  fi
fi

need_adb_restart=0
if ! pidof adbd >/dev/null 2>&1; then
  need_adb_restart=1
elif grep -q ':15B3' /proc/net/tcp 2>/dev/null; then
  need_adb_restart=1
elif [ ! -e /dev/usb-ffs/adb/ep1 ]; then
  need_adb_restart=1
fi

if [ "$need_adb_restart" = "1" ]; then
  if grep -q ':08AE' /proc/net/tcp 2>/dev/null; then
    BLOCK_PORT=2222
  else
    BLOCK_PORT=53
  fi
  PIDS=$(pidof adbd)
  [ -n "$PIDS" ] && kill $PIDS 2>/dev/null
  sleep 1
  ADB_TCP_PORT=$BLOCK_PORT setsid /usr/bin/adbd >/dev/null 2>&1 &
  # 等 adbd 写好 functionfs 描述符（ep1 出现）后再绑定 UDC，否则 -19
  i=0
  while [ $i -lt 10 ] && [ ! -e /dev/usb-ffs/adb/ep1 ]; do sleep 1; i=$((i+1)); done
fi

# 4) 功能有变化或 USB 未绑定则重绑 UDC
if [ "$ADDED" = "1" ] || [ "$need_adb_restart" = "1" ] || [ "$(cat $G/UDC 2>/dev/null)" != "fe500000.usb" ]; then
  echo "" > "$G/UDC" 2>/dev/null
  sleep 1
  echo fe500000.usb > "$G/UDC" 2>/dev/null
  sleep 2
  if [ "$(cat /sys/class/udc/fe500000.usb/state 2>/dev/null)" != "configured" ]; then
    sleep 2
    echo fe500000.usb > "$G/UDC" 2>/dev/null
  fi
fi

# 5) 网络优化与守护
if [ -x /userdisk/net/netopt.sh ]; then
  sh /userdisk/net/netopt.sh
fi

pgrep -f netwatch.sh >/dev/null 2>&1 || setsid sh /userdisk/net/netwatch.sh < /dev/null > /dev/null 2>&1 &

mkdir -p /userdisk/diag
[ -f /userdisk/diag/monwatch.sh ] && chmod +x /userdisk/diag/monwatch.sh 2>/dev/null
if [ -x /userdisk/diag/monwatch.sh ]; then
  pgrep -f "monwa[t]ch\.sh" >/dev/null 2>&1 || setsid sh /userdisk/diag/monwatch.sh < /dev/null > /dev/null 2>&1 &
fi

echo "$(date) skip_login hook: sshd + adb(usb-only) + netopt" >> /userdisk/diag/boot.log

sh /userdisk/cam/boot.sh
exit 0
