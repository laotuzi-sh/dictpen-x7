#!/bin/sh
echo "== procs =="
ps | grep -E 'camserve|camwatch' | grep -v grep
echo "== hook append =="
if grep -q "cam/boot.sh" /userdisk/skip_re/skip_login.sh; then
  echo "hook already present"
else
  sed -i 's|^exit 0|sh /userdisk/cam/boot.sh\nexit 0|' /userdisk/skip_re/skip_login.sh
  echo "hook added"
fi
tail -5 /userdisk/skip_re/skip_login.sh
echo "== http local =="
wget -q -O- http://127.0.0.1:8080/ 2>/dev/null | head -c 300
echo
echo "== logs =="
tail -3 /userdisk/cam/camwatch.log 2>/dev/null
tail -3 /userdisk/cam/camserve.log 2>/dev/null
