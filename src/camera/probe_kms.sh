#!/bin/sh
# 定位 kmssink 卡死位置：查看阻塞的系统调用与线程栈
echo "=== stop UI ==="
pkill -f "guardian_run /usr/bin/runDictPen"
pkill -f "/usr/bin/runDictPen"
i=0
while [ $i -lt 10 ]; do
    pkill -9 -f "/usr/bin/miniapp"
    pkill -9 -f "/usr/bin/CaptureFrame"
    sleep 0.3
    [ -z "$(pidof miniapp)" ] && break
    i=$((i+1))
done
sleep 1
cat /sys/kernel/debug/dri/0/clients
echo "=== run gst in background ==="
export GST_VIDEO_FLIP_USE_RGA=1
GST_DEBUG_NO_COLOR=1 GST_DEBUG=3 gst-launch-1.0 -v videotestsrc num-buffers=10 ! video/x-raw,format=NV12,width=480,height=960,framerate=30/1 ! kmssink force-modesetting=true sync=false > /tmp/gst.log 2>&1 &
GPID=$!
sleep 4
PID=$(pidof gst-launch-1.0)
echo "gst pid=$PID gpid=$GPID"
if [ -n "$PID" ]; then
    echo "--- status ---"
    grep -E "State|Threads" /proc/$PID/status
    echo "--- wchan ---"
    cat /proc/$PID/wchan; echo
    echo "--- syscall ---"
    cat /proc/$PID/syscall 2>/dev/null
    echo "--- stack ---"
    cat /proc/$PID/stack 2>/dev/null
    echo "--- fds ---"
    ls -l /proc/$PID/fd 2>/dev/null | grep -E "dri|mpp"
    echo "--- threads ---"
    for t in /proc/$PID/task/*; do
        echo "$t: $(cat $t/comm 2>/dev/null) wchan=$(cat $t/wchan 2>/dev/null) state=$(grep State $t/status 2>/dev/null)"
    done
fi
echo "=== gst log tail ==="
kill -9 $GPID 2>/dev/null
sleep 0.5
tail -50 /tmp/gst.log
echo "=== restore UI ==="
sh /userdisk/cam/ui_restart.sh
