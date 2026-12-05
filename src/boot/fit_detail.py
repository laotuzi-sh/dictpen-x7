import struct, hashlib, sys
p = r"<PROJECT_ROOT>\boot\boot_a.img"
d = open(p, "rb").read()
def be32(b, o): return struct.unpack(">I", b[o:o+4])[0]
magic, totalsize, off_s, off_str, off_rsv, ver, last, cpuid, sz_str, sz_struct = struct.unpack(">10I", d[:40])
print("FIT magic %x totalsize 0x%x filelen %d" % (magic, totalsize, len(d)))
print("off_struct 0x%x off_strings 0x%x off_rsv 0x%x ver %d last %d size_strings %d size_struct %d" % (off_s, off_str, off_rsv, ver, last, sz_str, sz_struct))
strings = d[off_str:off_str+sz_str]
def gs(off):
    e = strings.find(b"\0", off); return strings[off:e].decode("utf-8", "replace")
o = off_s; cur = ""; stack = []; nodes = {}; prop_off = {}
while True:
    tag = be32(d, o); o += 4
    if tag == 1:
        e = d.find(b"\0", o); name = d[o:e].decode(); o = (e + 4) & ~3
        cur = ("/" + name if name else "/") if cur in ("", "/") else cur + "/" + name
        stack.append(cur); nodes[cur] = {}
    elif tag == 2:
        stack.pop(); cur = stack[-1] if stack else ""
    elif tag == 3:
        plen = be32(d, o); o += 4; noff = be32(d, o); o += 4
        pn = gs(noff); val = d[o:o+plen]
        nodes[cur][pn] = val; prop_off[(cur, pn)] = o
        o = (o + plen + 3) & ~3
    elif tag == 4:
        pass
    elif tag == 9:
        break
    else:
        raise SystemExit("tag %d" % tag)
for pth in ["/images/fdt", "/images/fdt/hash", "/images/kernel", "/images/kernel/hash", "/configurations/conf", "/configurations/conf/signature"]:
    print("==", pth)
    for k, v in nodes.get(pth, {}).items():
        if k == "data":
            print("   data = <%d bytes>" % len(v)); continue
        if k == "value":
            print("   value = %s (len %d) @0x%x" % (v.hex(), len(v), prop_off[(pth, k)])); continue
        try: sv = v.rstrip(b"\0").decode()
        except Exception: sv = v.hex()
        print("   %s = %r @0x%x" % (k, sv, prop_off[(pth, k)]))
# dtb_venc header
dv = open(r"<PROJECT_ROOT>\boot\dtb_venc.dtb", "rb").read()
print("dtb_venc len", len(dv), "header totalsize", struct.unpack(">I", dv[4:8])[0], "magic", dv[:4].hex())
print("sha256(dtb_venc) =", hashlib.sha256(dv).hexdigest())
fit_fdt = d[0x800:0x800+int.from_bytes(nodes["/images/fdt"]["data-size"], "big")]
print("sha256(orig fdt) =", hashlib.sha256(fit_fdt).hexdigest())
print("orig fdt hash value=", nodes["/images/fdt/hash"]["value"].hex())
