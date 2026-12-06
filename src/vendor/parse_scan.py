import re
p = r'<PROJECT_ROOT>\vendor_analysis\wifi_scan.txt'
aps = []
cur = None
for l in open(p, encoding='utf-8', errors='ignore'):
    m = re.match(r'BSS ([0-9a-f:]{17})', l)
    if m:
        cur = {'bssid': m.group(1), 'ssid': '?', 'freq': 0, 'signal': 0}
        aps.append(cur)
    elif cur is not None:
        s = l.strip()
        if s.startswith('freq:'):
            cur['freq'] = int(float(s.split(':')[1]))
        elif s.startswith('signal:'):
            cur['signal'] = float(s.split(':')[1].split()[0])
        elif s.startswith('SSID:'):
            cur['ssid'] = s[5:].strip()
for a in sorted(aps, key=lambda x: -x['signal']):
    print(f"{a['signal']:6.1f} dBm  {a['freq']:5d} MHz  {a['ssid'][:24]:24s} {a['bssid']}")
