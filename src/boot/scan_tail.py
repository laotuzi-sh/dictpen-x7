import struct, hashlib
p = r"<PROJECT_ROOT>\boot\boot_a.img"
d = open(p, "rb").read()
kernel = d[0xfa00:0xfa00+0x9f5008]
print("kernel sha256:", hashlib.sha256(kernel).hexdigest())
print("fit hash value: ec6bb49633f8041467bebd949231ccd1f7c50d3682b862a1437e2fea94841459")
# 扫描 FIT 内容之后的非零区间
start = 0xfa00+0x9f5008
nonzero = []
i = start
n = len(d)
while i < n:
    if d[i] != 0:
        j = i
        while j < n and d[j] != 0:
            j += 1
        nonzero.append((i, j))
        i = j
    else:
        i += 1
print("content end 0x%x, nonzero ranges after: %s" % (start, [(hex(a), hex(b), b-a) for a, b in nonzero[:20]]), "count", len(nonzero))
print("root totalsize prop:", d[0x600-16:0x600].hex())
# 检查 0x600..0x800 区域
print("0x600..0x800 all zero:", all(x == 0 for x in d[0x600:0x800]))
print("0x800 dtb magic:", d[0x800:0x804].hex())
