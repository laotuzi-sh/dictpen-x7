#!/bin/sh
echo "=== HOSTS ==="
head -3 /etc/hosts
echo "=== CURL dict ==="
i=1
while [ $i -le 3 ]; do
  curl -s -o /dev/null -w "dict http=%{http_code} dns=%{time_namelookup} conn=%{time_connect} tls=%{time_appconnect} ttfb=%{time_starttransfer} total=%{time_total}\n" --max-time 30 https://dict.youdao.com/
  i=$((i+1))
done
echo "=== CURL hardware-app (small) ==="
curl -s -o /dev/null -w "hwapp http=%{http_code} conn=%{time_connect} tls=%{time_appconnect} ttfb=%{time_starttransfer} total=%{time_total}\n" --max-time 30 https://hardware-app.youdao.com/
echo "=== APP ERRORS (last 3 min) ==="
grep -cE "timeout|timed out" /userdata/applog/YD_PEN_APP.log
echo "=== DONE ==="
