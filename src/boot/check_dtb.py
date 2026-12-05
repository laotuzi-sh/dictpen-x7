import struct, sys

path = r"<PROJECT_ROOT>\boot\dtb_venc.dtb"
buf = open(path, "rb").read()

def be32(o): return struct.unpack(">I", buf[o:o+4])[0]

magic, totalsize, off_struct, off_strings, off_rsv, ver, lastver, cpuid, size_strings, size_struct = struct.unpack(">10I", buf[:40])
assert magic == 0xd00dfeed
strings = buf[off_strings:off_strings+size_strings]
def gs(off):
    e = strings.find(b"\x00", off)
    return strings[off:e].decode("utf-8", "replace")

o = off_struct
pathstack = []
cur = ""
nodes = {}
while True:
    tag = be32(o); o += 4
    if tag == 1:
        e = buf.find(b"\x00", o)
        name = buf[o:e].decode()
        o = (e + 4) & ~3
        if cur in ("", "/"):
            cur = "/" + name if name else "/"
        else:
            cur = cur + "/" + name
        nodes[cur] = {}
        pathstack.append(cur)
    elif tag == 2:
        pathstack.pop()
        cur = pathstack[-1] if pathstack else ""
    elif tag == 3:
        plen = be32(o); o += 4
        noff = be32(o); o += 4
        pname = gs(noff)
        val = buf[o:o+plen]
        o = (o + plen + 3) & ~3
        nodes[cur][pname] = val
    elif tag == 4:
        pass
    elif tag == 9:
        break

print("DTB totalsize", totalsize, "parsed nodes", len(nodes))
for p in ("/rkvenc@ff360000", "/iommu@ff36f000", "/mpp-srv"):
    print("\n", p, "exists" if p in nodes else "MISSING")
    if p in nodes:
        for k, v in nodes[p].items():
            if k in ("status", "compatible", "phandle", "iommus", "rockchip,srv", "power-domains", "taskqueue-node", "resetgroup-node", "clocks", "resets", "interrupts", "reg"):
                if len(v) in (4, 8) and k not in ("compatible",):
                    print("   %-22s = 0x%x" % (k, int.from_bytes(v, "big")))
                else:
                    print("   %-22s = %s" % (k, v.replace(b"\x00", b" ").decode("utf-8", "replace")))
print("\npower domains 0x40 and mmu 0x72 referenced:",
      any(b"\x00\x00\x00\x40" in v for v in nodes["/rkvenc@ff360000"].values()),
      any(b"\x00\x00\x00\x72" in v for v in nodes["/rkvenc@ff360000"].values()))
