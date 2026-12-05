#!/bin/sh
chmod +x /userdisk/cam/h264bench
echo "== 480x960 t2 =="
/userdisk/cam/h264bench 480 960 120 1500000 2
echo "== 480x960 t4 =="
/userdisk/cam/h264bench 480 960 120 1500000 4
echo "== 640x480 t2 =="
/userdisk/cam/h264bench 640 480 120 1500000 2
echo "== 1280x720 t2 =="
/userdisk/cam/h264bench 1280 720 60 2500000 2
echo "== 960x540 t2 =="
/userdisk/cam/h264bench 960 540 90 2000000 2
