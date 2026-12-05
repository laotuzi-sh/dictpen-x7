#!/bin/sh
# 清理孤儿照片组: 有 dng 但没有同名 jpg 的组, 删除 dng/raw/json
# 产出清单 /userdisk/cam/cleanup_orphans_20261129.txt
P=/userdisk/photos
M=/userdisk/cam/cleanup_orphans_20261129.txt
: > "$M"
n=0
tot=0
for f in "$P"/*.dng; do
    [ -e "$f" ] || continue
    b=$(basename "$f" .dng)
    [ -f "$P/$b.jpg" ] && continue
    s=0
    for e in dng raw json; do
        [ -f "$P/$b.$e" ] && s=$((s + $(stat -c%s "$P/$b.$e")))
    done
    echo "$b $s" >> "$M"
    n=$((n + 1))
    tot=$((tot + s))
done
echo "count=$n total_bytes=$tot" >> "$M"
while read -r b s; do
    case "$b" in count=*) continue;; esac
    rm -f "$P/$b.dng" "$P/$b.raw" "$P/$b.json"
done < "$M"
echo "cleanup done: count=$n bytes=$tot"
