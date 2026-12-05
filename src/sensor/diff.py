import re
vp = r"<PROJECT_ROOT>\gc05a2\rk_develop510_gc05a2.c"
up = r"<PROJECT_ROOT>\gc05a2\upstream_gc05a2_full.c"
vlines = open(vp, encoding='utf-8', errors='replace').read().splitlines()
ulines = open(up, encoding='utf-8', errors='replace').read().splitlines()

def parse_regval(lines, start_pat, end_pat=None):
    d = {}
    i = next(i for i,l in enumerate(lines) if start_pat in l)
    j = i+1
    while j < len(lines) and not lines[j].startswith('};'):
        m = re.search(r'\{\s*(0x[0-9a-fA-F]{4})\s*,\s*(0x[0-9a-fA-F]{1,4})\s*\}', lines[j])
        if m:
            d[int(m.group(1),16)] = int(m.group(2),16)
        j += 1
    return d

vglob = parse_regval(vlines, 'gc05a2_global_regs')
print("vendor global entries", len(vglob))
for r in [0x0340,0x0341,0x0342,0x0343,0x0344,0x0345,0x0346,0x0347,0x0348,0x0349,0x034a,0x034b,0x034c,0x034d,0x034e,0x034f,0x0350,0x0351,0x0080,0x0081,0x0082,0x0083,0x0084,0x0085,0x0086,0x0087,0x0088,0x0089,0x008a,0x008b,0x008c,0x008d,0x008e,0x008f,0x0090,0x0091,0x0092,0x0093,0x0094,0x0095,0x0096,0x0097,0x0202,0x0203]:
    print(hex(r), hex(vglob[r]) if r in vglob else "-")

def parse_cci(lines, start_pat):
    d = {}
    i = next(i for i,l in enumerate(lines) if start_pat in l)
    j = i+1
    while j < len(lines) and not lines[j].strip().startswith('};'):
        m = re.search(r'CCI_REG(8|16)\((0x[0-9a-fA-F]+)\)\s*,\s*(0x[0-9a-fA-F]+|[-0-9]+)', lines[j])
        if m:
            d[int(m.group(2),16)] = int(m.group(3),0) & 0xffff
        j += 1
    return d
m2592 = parse_cci(ulines, 'mode_2592x1944')
m720  = parse_cci(ulines, 'mode_1280x720')
print("mainline 2592", len(m2592), "720", len(m720))
print("=== diff 2592 -> 720 (only in 720 or value differs) ===")
keys = sorted(set(m2592) | set(m720))
n=0
for k in keys:
    a = m2592.get(k); b = m720.get(k)
    if a != b:
        print(hex(k), "2592=", hex(a) if a is not None else "-", "720=", hex(b) if b is not None else "-")
        n+=1
print("diff count", n)
