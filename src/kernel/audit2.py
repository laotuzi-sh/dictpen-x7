import struct
p = r"<PROJECT_ROOT>\kernel\boot_a.img"
d = open(p,'rb').read()
magic, totalsize = struct.unpack('>II', d[0:8])
print("fdt magic=%08x totalsize=%d" % (magic, totalsize))
print("--- context around 0x742e ---")
print(repr(d[0x742e-48:0x742e+48]))
print("--- whole-image string scan (kernel may be uncompressed Image) ---")
for kw in [b'rkvenc', b'rk_venc', b'vepu540', b'vepu', b'mpp_venc', b'venc', b'gc05a2', b'GC05A2', b'2592x1944', b'1280x720', b'1920x1080', b'H.264']:
    idx=[]; s=0
    while len(idx) < 12:
        i = d.find(kw, s)
        if i < 0: break
        idx.append(hex(i)); s = i+1
    print(kw.decode(), "count_shown=%d" % len(idx), idx)
