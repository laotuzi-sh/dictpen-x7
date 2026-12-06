#!/bin/sh
echo "### grep -iE mpp/h264/venc/encod in /userdisk/diag/*.log (tail 60)"
grep -i -e mpp -e h264 -e venc -e encod /userdisk/diag/*.log 2>/dev/null | tail -60
echo "grep_done"
echo
echo "### ls -l /userdisk/diag/*.log"
ls -l /userdisk/diag/*.log 2>&1
echo
echo "### grep in /userdisk/cam/last_run.log"
grep -i -e mpp -e h264 -e venc -e encod /userdisk/cam/last_run.log 2>/dev/null
echo "grep2_done"
