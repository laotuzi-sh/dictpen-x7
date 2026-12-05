import lzma
p = r"<PROJECT_ROOT>\kernel\boot_a.img"
d = open(p,'rb').read()
head = d[:0x200000]
print("--- DTB strings (first 2MB) ---")
for kw in [b'venc', b'vpu', b'rkvdec', b'gc05a2']:
    idx=[]; s=0
    while len(idx) < 10:
        i = head.find(kw, s)
        if i < 0: break
        idx.append(hex(i)); s = i+1
    print(kw.decode(), idx)
print("--- kernel decompress ---")
i = d.find(b'\xfd7zXZ\x00')
print("xz at", hex(i))
out = b''
try:
    dec = lzma.LZMADecompressor(format=lzma.FORMAT_XZ)
    out = dec.decompress(d[i:])
    print("decompressed", len(out))
except Exception as e:
    print("xz err", type(e).__name__, e)
print("--- kernel strings count ---")
for kw in [b'rkvenc', b'vepu540', b'mpp_venc', b'rk3562-venc', b'gc05a2', b'GC05A2', b'H.264 Encoder', b'1280x720']:
    print(kw.decode(), out.count(kw))
