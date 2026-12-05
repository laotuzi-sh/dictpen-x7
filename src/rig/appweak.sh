#!/bin/sh
echo "=== HTTP ELAPSED (last 12) ==="
grep -o 'response.elapsed=[0-9.]*' /userdata/applog/YD_PEN_APP.log 2>/dev/null | tail -12
echo "=== TIMEOUT COUNT (tail 600 lines) ==="
tail -600 /userdata/applog/YD_PEN_APP.log 2>/dev/null | grep -c "timeout"
echo "=== RECENT POLLS ==="
grep "hardware/list" /userdata/applog/YD_PEN_APP.log 2>/dev/null | tail -3 | cut -c1-80
echo "=== RECENT ERRORS ==="
tail -600 /userdata/applog/YD_PEN_APP.log 2>/dev/null | grep -iE "timeout|fail|error" | tail -8 | cut -c1-140
echo "=== DONE ==="
