import re
p = r'<PROJECT_ROOT>\vendor_analysis\wifi_scan2.txt'
want = '<MAC>'
lines = open(p, encoding='utf-8', errors='ignore').read().splitlines()
out = []
on = False
for l in lines:
    if l.startswith('BSS '):
        on = want in l
    if on:
        out.append(l)
print('\n'.join(out[:80]))
