#!/bin/sh
for p in $(pidof camserve); do kill -9 "$p" 2>/dev/null; done
for p in $(pidof album_test); do kill -9 "$p" 2>/dev/null; done
sleep 1
cp -f /userdisk/cam/album_new /userdisk/cam/camserve
chmod 755 /userdisk/cam/camserve
setsid /userdisk/cam/camserve 8080 </dev/null >>/userdisk/cam/camserve.log 2>&1 &
sleep 2
cp -f /userdisk/photos/last29.jpg /userdisk/photos/zz_deltest.jpg 2>/dev/null
echo "PROC:"; ps | grep camserve | grep -v grep
echo "TESTFILE:"; ls -l /userdisk/photos/zz_deltest.jpg 2>&1
echo "COUNT:"; ls /userdisk/photos | wc -l
