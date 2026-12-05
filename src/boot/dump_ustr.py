import re
path = r"<PROJECT_ROOT>\boot\uboot_a.img"
data = open(path, "rb").read()
strs = [(m.start(), m.group().decode("latin1")) for m in re.finditer(rb"[\x20-\x7e]{4,}", data)]
ranges = [(0x07e800, 0x07f000), (0x08b900, 0x08c950), (0x090a00, 0x090e50), (0x09f350, 0x09f500), (0x092500, 0x092700)]
for lo, hi in ranges:
    print("=== 0x%x - 0x%x" % (lo, hi))
    for o, s in strs:
        if lo <= o < hi:
            print("0x%06x  %s" % (o, s))
