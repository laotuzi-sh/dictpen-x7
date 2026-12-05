#!/bin/sh
echo "== mount =="
mount | grep -E ' / |/etc|/data|/userdisk'
echo "== pcba =="
get_pcba_version 2>/dev/null
echo "== write test /etc =="
if echo t > /etc/_wtest 2>/dev/null; then echo ETC_WRITABLE; rm -f /etc/_wtest; else echo ETC_RO; fi
echo "== write test /data/cfg =="
if echo t > /data/cfg/_wtest 2>/dev/null; then echo CFG_WRITABLE; rm -f /data/cfg/_wtest; else echo CFG_RO; fi
echo "== dictpen conf source =="
grep -n "Idle" -A12 /data/cfg/input-event-daemon.conf
echo "== screen state helpers =="
ls -l /usr/bin/hal-screen /usr/bin/len_onoff.sh 2>/dev/null
echo "== uinput =="
ls -l /dev/uinput 2>/dev/null
echo "== busybox httpd =="
busybox 2>/dev/null | grep -o httpd | head -1
